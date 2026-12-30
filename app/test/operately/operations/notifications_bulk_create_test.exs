defmodule Operately.Operations.NotificationsBulkCreateTest do
  use Operately.DataCase

  alias Ecto.Adapters.SQL.Sandbox
  alias Operately.ActivitiesFixtures
  alias Operately.Notifications
  alias Operately.Notifications.{BufferedEmailWorker, EmailBatch, Notification}

  test "ordinary notifications skip pending invitees even after their links expire" do
    ctx = Factory.setup(%{})
    person = Operately.PeopleFixtures.person_fixture(%{company_id: ctx.company.id, email: "pending@example.com"})
    {:ok, link} = Operately.InviteLinks.PersonalInvitation.create(ctx.creator, person, :manual)
    Repo.update!(change(link, expires_at: DateTime.add(DateTime.utc_now(:second), -60)))
    activity = ActivitiesFixtures.activity_fixture(author_id: ctx.creator.id, action: "project_created")

    Oban.Testing.with_testing_mode(:manual, fn ->
      inputs = for id <- [person.id, ctx.creator.id], do: buffered_notification(id, activity.id)
      assert {:ok, [notification]} = Notifications.bulk_create(inputs)
      assert notification.person_id == ctx.creator.id
      refute Repo.get_by(Notification, person_id: person.id)
    end)
  end

  test "concurrent buffered notifications for one person share a batch and its fixed delivery job" do
    with_committed_fixtures(fn ctx, activity ->
      inputs = [buffered_notification(ctx.creator.id, activity.id)]

      {first, second} = start_writers(inputs, inputs)
      release_writers(first, second)

      {first_result, second_result} = await_writers(first, second)
      assert {:ok, [first_notification]} = first_result
      assert {:ok, [second_notification]} = second_result

      assert_batch_assignments([first_notification, second_notification], [ctx.creator.id])
    end)
  end

  test "overlapping recipients are locked in person ID order regardless of input order" do
    with_committed_fixtures(fn ctx, activity ->
      first_person_id = ctx.creator.id
      second_person_id = ctx.other_person.id
      first_inputs = [buffered_notification(first_person_id, activity.id), buffered_notification(second_person_id, activity.id)]
      second_inputs = Enum.reverse(first_inputs)

      {first, second} = start_writers(first_inputs, second_inputs)
      release_writers(first, second)

      {first_result, second_result} = await_writers(first, second)
      assert {:ok, first_notifications} = first_result
      assert {:ok, second_notifications} = second_result

      assert_lock_order([:first, :second], [first_person_id, second_person_id])
      assert_batch_assignments(first_notifications ++ second_notifications, [first_person_id, second_person_id])
    end)
  end

  defp with_committed_fixtures(test) do
    Sandbox.unboxed_run(Repo, fn ->
      ctx = Factory.setup(%{}) |> Factory.add_company_member(:other_person)
      activity = ActivitiesFixtures.activity_fixture(author_id: ctx.creator.id, action: "project_created")

      try do
        Oban.Testing.with_testing_mode(:manual, fn -> test.(ctx, activity) end)
      after
        person_ids = [ctx.creator.id, ctx.other_person.id]
        batch_ids = Repo.all(from batch in EmailBatch, where: batch.person_id in ^person_ids, select: batch.id)

        Repo.delete_all(from job in Oban.Job, where: job.worker == ^inspect(BufferedEmailWorker) and job.args["email_batch_id"] in ^batch_ids)
        Repo.delete_all(from notification in Notification, where: notification.activity_id == ^activity.id)
        Repo.delete_all(from batch in EmailBatch, where: batch.id in ^batch_ids)
        Repo.delete!(activity)
        Repo.delete!(ctx.company)
        Repo.delete!(ctx.account)
        Repo.delete!(Repo.get!(Operately.People.Account, ctx.other_person.account_id))
      end
    end)
  end

  defp buffered_notification(person_id, activity_id) do
    %{person_id: person_id, activity_id: activity_id, should_send_email: true}
  end

  defp start_writers(first_inputs, second_inputs) do
    parent = self()
    first = Task.async(fn -> run_writer(parent, :first, first_inputs) end)
    second = Task.async(fn -> run_writer(parent, :second, second_inputs) end)
    {first, second}
  end

  defp run_writer(parent, name, inputs) do
    Sandbox.unboxed_run(Repo, fn ->
      handler_id = {__MODULE__, self()}
      worker = self()

      :ok =
        :telemetry.attach(
          handler_id,
          [:operately, :repo, :query],
          fn _, _, metadata, _ ->
            if self() == worker do
              track_writer_query(parent, name, metadata)
            end
          end,
          nil
        )

      try do
        Oban.Testing.with_testing_mode(:manual, fn -> Notifications.bulk_create(inputs) end)
      rescue
        error -> {:raised, error}
      after
        :telemetry.detach(handler_id)
      end
    end)
  end

  defp track_writer_query(parent, name, metadata) do
    cond do
      String.starts_with?(metadata.query, ~s(INSERT INTO "notifications")) ->
        send(parent, {:inserted, name, self()})

        receive do
          :continue -> :ok
        after
          5_000 -> raise "notification writer was not released"
        end

      String.contains?(metadata.query, ~s(FROM "people")) and String.contains?(metadata.query, "FOR ") ->
        send(parent, {:recipient_locked, name, hd(metadata.params)})

      true ->
        :ok
    end
  end

  defp release_writers(first, second) do
    assert_receive {:inserted, :first, first_pid}, 5_000
    assert_receive {:inserted, :second, second_pid}, 5_000
    assert first_pid == first.pid
    assert second_pid == second.pid
    send(first_pid, :continue)
    send(second_pid, :continue)
  end

  defp await_writers(first, second) do
    {Task.await(first, 10_000), Task.await(second, 10_000)}
  end

  defp assert_lock_order(writer_names, expected_person_ids) do
    locks =
      for _ <- 1..4 do
        assert_receive {:recipient_locked, writer, person_id}, 5_000
        {writer, person_id}
      end

    expected_lock_order =
      expected_person_ids
      |> Enum.map(fn person_id ->
        {:ok, encoded_id} = Ecto.UUID.dump(person_id)
        encoded_id
      end)
      |> Enum.sort()

    for writer <- writer_names do
      person_ids = for {^writer, person_id} <- locks, do: person_id
      assert person_ids == expected_lock_order
    end
  end

  defp assert_batch_assignments(created_notifications, person_ids) do
    notification_ids = Enum.map(created_notifications, & &1.id)
    assert length(Enum.uniq(notification_ids)) == length(created_notifications)

    persisted_notifications = Notifications.list_notifications(notification_ids)
    assert length(persisted_notifications) == length(notification_ids)

    for person_id <- person_ids do
      [batch] = Repo.all(from batch in EmailBatch, where: batch.person_id == ^person_id and batch.status == :scheduled and batch.send_at > ^NaiveDateTime.utc_now())
      notifications = Enum.filter(persisted_notifications, &(&1.person_id == person_id))
      assert length(notifications) == div(length(created_notifications), length(person_ids))
      assert Enum.all?(notifications, &(&1.email_batch_id == batch.id))
      assert batch.send_at == NaiveDateTime.add(batch.window_started_at, batch.window_minutes * 60, :second)

      jobs = Repo.all(from job in Oban.Job, where: job.worker == ^inspect(BufferedEmailWorker) and job.args["email_batch_id"] == ^batch.id)
      assert length(jobs) == 1
      assert_in_delta DateTime.diff(hd(jobs).scheduled_at, DateTime.from_naive!(batch.send_at, "Etc/UTC")), 0, 2
    end
  end
end
