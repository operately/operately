defmodule OperatelyEmail.Cron.DailySummaryTest do
  use Operately.DataCase
  use Oban.Testing, repo: Operately.Repo

  import ExUnit.CaptureLog
  import Swoosh.TestAssertions
  import Mock

  import Operately.ActivitiesFixtures
  import Operately.NotificationsFixtures

  alias Operately.Notifications.Notification
  alias Operately.Operations.ReactionAdding
  alias Operately.People.{Account, Person}
  alias OperatelyEmail.Cron.DailySummary
  alias OperatelyWeb.Paths

  setup ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_goal(:goal, :space)

    Operately.People.update_person(ctx.creator, %{preferences: %{notifications: %{send_daily_summary: true}}})

    {:ok, ctx}
  end

  describe "people_who_want_daily_summary_emails/0" do
    test "returns only people with account emails and daily summary preference enabled", ctx do
      ctx =
        ctx
        |> Factory.add_company_member(:enabled_member, preferences: %{notifications: %{send_daily_summary: true}})
        |> Factory.add_company_member(:disabled_member, preferences: %{notifications: %{send_daily_summary: false}})
        |> Factory.add_company_member(:suspended_member, suspended: true, preferences: %{notifications: %{send_daily_summary: true}})
        |> Factory.add_company_member(:removed_member, suspended_at: DateTime.utc_now(), preferences: %{notifications: %{send_daily_summary: true}})

      {:ok, no_account_member} =
        Operately.People.create_person(%{
          company_id: ctx.company.id,
          full_name: "No Account Member",
          preferences: %{notifications: %{send_daily_summary: true}}
        })

      people = DailySummary.people_who_want_daily_summary_emails()

      assert MapSet.new(Enum.map(people, & &1.id)) == MapSet.new([ctx.creator.id, ctx.enabled_member.id])
      refute Enum.any?(people, &(&1.id == ctx.disabled_member.id))
      refute Enum.any?(people, &(&1.id == no_account_member.id))
      assert Enum.all?(people, &Ecto.assoc_loaded?(&1.account))
      assert Enum.all?(people, &Ecto.assoc_loaded?(&1.company))
    end
  end

  describe "people_with_daily_summary_schedule/1" do
    test "returns schedule offsets based on delivery time and timezone", ctx do
      ctx =
        ctx
        |> Factory.add_company_member(:new_york_due, timezone: "America/New_York", preferences: %{notifications: %{send_daily_summary: true, daily_summary_delivery_time: "14:00"}})
        |> Factory.add_company_member(:new_york_not_due, timezone: "America/New_York", preferences: %{notifications: %{send_daily_summary: true, daily_summary_delivery_time: "15:00"}})
        |> Factory.add_company_member(:invalid_timezone_due, timezone: "America/New_Jersey", preferences: %{notifications: %{send_daily_summary: true, daily_summary_delivery_time: "18:00"}})
        |> Factory.add_company_member(:disabled_member, preferences: %{notifications: %{send_daily_summary: false, daily_summary_delivery_time: "18:00"}})
        |> Factory.add_company_member(:suspended_member, suspended: true, preferences: %{notifications: %{send_daily_summary: true}})
        |> Factory.add_company_member(:removed_member, suspended_at: DateTime.utc_now(), preferences: %{notifications: %{send_daily_summary: true}})

      {:ok, no_account_member} =
        Operately.People.create_person(%{
          company_id: ctx.company.id,
          full_name: "No Account Member",
          preferences: %{notifications: %{send_daily_summary: true, daily_summary_delivery_time: "18:00"}}
        })

      schedules = DailySummary.people_with_daily_summary_schedule(~U[2026-04-08 18:00:00Z])
      schedule_by_person = Map.new(schedules, fn row -> {row.person_id, row.schedule_in_seconds} end)

      assert schedule_by_person[ctx.creator.id] == 0
      assert schedule_by_person[ctx.new_york_due.id] == 0
      assert schedule_by_person[ctx.new_york_not_due.id] == 3600
      assert schedule_by_person[ctx.invalid_timezone_due.id] == 0

      refute Map.has_key?(schedule_by_person, ctx.disabled_member.id)
      refute Map.has_key?(schedule_by_person, no_account_member.id)
      refute Map.has_key?(schedule_by_person, ctx.suspended_member.id)
      refute Map.has_key?(schedule_by_person, ctx.removed_member.id)
    end

    test "uses default delivery time when preference is missing", ctx do
      ctx =
        ctx
        |> Factory.add_company_member(:default_time_member, timezone: "Etc/UTC", preferences: %{notifications: %{send_daily_summary: true}})

      schedules = DailySummary.people_with_daily_summary_schedule(~U[2026-04-08 17:30:00Z])
      schedule_by_person = Map.new(schedules, fn row -> {row.person_id, row.schedule_in_seconds} end)

      assert schedule_by_person[ctx.default_time_member.id] == 1800
    end

    test "rolls over to the next local day when delivery time already passed", ctx do
      ctx =
        ctx
        |> Factory.add_company_member(:past_due_member, timezone: "Etc/UTC", preferences: %{notifications: %{send_daily_summary: true, daily_summary_delivery_time: "17:00"}})

      schedules = DailySummary.people_with_daily_summary_schedule(~U[2026-04-08 18:00:00Z])
      schedule_by_person = Map.new(schedules, fn row -> {row.person_id, row.schedule_in_seconds} end)

      assert schedule_by_person[ctx.past_due_member.id] == 82_800
    end

    test "falls back to UTC when timezone is invalid or missing", ctx do
      ctx =
        ctx
        |> Factory.add_company_member(:invalid_timezone_member, timezone: "America/New_Jersey", preferences: %{notifications: %{send_daily_summary: true, daily_summary_delivery_time: "19:00"}})
        |> Factory.add_company_member(:nil_timezone_member, timezone: nil, preferences: %{notifications: %{send_daily_summary: true, daily_summary_delivery_time: "19:00"}})

      schedules = DailySummary.people_with_daily_summary_schedule(~U[2026-04-08 18:00:00Z])
      schedule_by_person = Map.new(schedules, fn row -> {row.person_id, row.schedule_in_seconds} end)

      assert schedule_by_person[ctx.invalid_timezone_member.id] == 3600
      assert schedule_by_person[ctx.nil_timezone_member.id] == 3600
    end

    test "keeps second-level precision when computing offsets", ctx do
      ctx =
        ctx
        |> Factory.add_company_member(:precision_member, timezone: "Etc/UTC", preferences: %{notifications: %{send_daily_summary: true, daily_summary_delivery_time: "19:00"}})

      schedules = DailySummary.people_with_daily_summary_schedule(~U[2026-04-08 18:23:10Z])
      schedule_by_person = Map.new(schedules, fn row -> {row.person_id, row.schedule_in_seconds} end)

      assert schedule_by_person[ctx.precision_member.id] == 2210
    end
  end

  describe "send_daily_summaries/1" do
    test "enqueues summary delivery jobs for each eligible person with the right schedule", ctx do
      ctx =
        ctx
        |> Factory.add_company_member(:new_york_due, timezone: "America/New_York", preferences: %{notifications: %{send_daily_summary: true, daily_summary_delivery_time: "14:00"}})
        |> Factory.add_company_member(:new_york_not_due, timezone: "America/New_York", preferences: %{notifications: %{send_daily_summary: true, daily_summary_delivery_time: "15:00"}})
        |> Factory.add_company_member(:disabled_member, preferences: %{notifications: %{send_daily_summary: false}})

      now = ~U[2026-04-08 18:00:00Z]

      Oban.Testing.with_testing_mode(:manual, fn ->
        before_enqueue = DateTime.utc_now()
        assert [:schedule_select, {:job_insert, 3}] = schedule_and_capture_queries(now)
        after_enqueue = DateTime.utc_now()

        jobs = all_enqueued(worker: DailySummary)

        assert Enum.all?(jobs, &(&1.queue == "mailer"))
        expected_args = for person <- [ctx.creator, ctx.new_york_due, ctx.new_york_not_due], do: %{"person_id" => person.id}
        assert Enum.sort(Enum.map(jobs, & &1.args)) == Enum.sort(expected_args)
        refute_enqueued(worker: DailySummary, args: %{person_id: ctx.disabled_member.id})

        jobs_by_person = Map.new(jobs, &{&1.args["person_id"], &1})
        creator_job = Map.fetch!(jobs_by_person, ctx.creator.id)
        ny_due_job = Map.fetch!(jobs_by_person, ctx.new_york_due.id)
        ny_not_due_job = Map.fetch!(jobs_by_person, ctx.new_york_not_due.id)

        assert seconds_diff(creator_job.scheduled_at, before_enqueue) >= -2
        assert seconds_diff(creator_job.scheduled_at, after_enqueue) <= 2
        due_gap = seconds_diff(creator_job.scheduled_at, ny_due_job.scheduled_at) |> abs()
        delayed_gap = seconds_diff(ny_not_due_job.scheduled_at, ny_due_job.scheduled_at)

        assert due_gap <= 2
        assert delayed_gap in 3598..3602
      end)
    end

    test "selects recipients without inserting jobs when nobody is eligible", ctx do
      {:ok, _} = Operately.People.update_person(ctx.creator, %{preferences: %{notifications: %{send_daily_summary: false}}})

      Oban.Testing.with_testing_mode(:manual, fn ->
        assert [:schedule_select] = schedule_and_capture_queries(~U[2026-04-08 18:00:00Z])
        refute_enqueued(worker: DailySummary)
      end)
    end

    test "inserts at most 1,000 jobs in each batch", ctx do
      recipient_ids = [ctx.creator.id | insert_summary_recipients(ctx.company, 1_000)]

      Oban.Testing.with_testing_mode(:manual, fn ->
        assert [:schedule_select, {:job_insert, 1_000}, {:job_insert, 1}] = schedule_and_capture_queries(~U[2026-04-08 18:00:00Z])
        assert scheduled_recipient_ids() == Enum.sort(recipient_ids)
      end)
    end

    test "schedules valid recipients individually after PostgreSQL rejects a job in the batch", ctx do
      opts = [preferences: %{notifications: %{send_daily_summary: true}}]

      ctx =
        ctx
        |> Factory.add_company_member(:rejected_member, opts)
        |> Factory.add_company_member(:other_member, opts)

      Repo.query!("""
      ALTER TABLE oban_jobs ADD CONSTRAINT reject_daily_summary_recipient
      CHECK (worker <> 'OperatelyEmail.Cron.DailySummary' OR args->>'person_id' <> '#{ctx.rejected_member.id}')
      """)

      log =
        capture_log(fn ->
          Oban.Testing.with_testing_mode(:manual, fn ->
            assert [:schedule_select, {:job_insert, :error} | retries] = schedule_and_capture_queries(~U[2026-04-08 18:00:00Z])
            assert Enum.frequencies(retries) == %{{:job_insert, 1} => 2, {:job_insert, :error} => 1}
            assert scheduled_recipient_ids() == Enum.sort([ctx.creator.id, ctx.other_member.id])
          end)
        end)

      assert log =~ "reject_daily_summary_recipient"
      assert log =~ ctx.rejected_member.id
    end

    test "continues with later batches when the outcome of an insert is unknown", ctx do
      recipient_ids = [ctx.creator.id | insert_summary_recipients(ctx.company, 1_000)]

      log =
        capture_log(fn ->
          with_mock Oban, [:passthrough],
            insert_all: fn changesets ->
              jobs = :meck.passthrough([changesets])

              if length(changesets) == 1_000 do
                raise DBConnection.ConnectionError, message: "connection lost after insert"
              end

              jobs
            end do
            Oban.Testing.with_testing_mode(:manual, fn ->
              assert [:schedule_select, {:job_insert, 1_000}, {:job_insert, 1}] = schedule_and_capture_queries(~U[2026-04-08 18:00:00Z])
              assert scheduled_recipient_ids() == Enum.sort(recipient_ids)
            end)
          end
        end)

      assert log =~ "connection lost after insert"
    end
  end

  describe "deliver_daily_summary/2" do
    test "renders a reaction emoji and its target link in both formats", ctx do
      ctx =
        ctx
        |> Factory.add_messages_board(:board, :space)
        |> Factory.add_message(:message, :board)
        |> Factory.add_space_member(:reactor, :space)

      Oban.Testing.with_testing_mode(:manual, fn ->
        assert {:ok, _} = ReactionAdding.run(ctx.reactor, ctx.message.id, :message, "🎉")
      end)

      flush_emails()
      assert :ok = DailySummary.deliver_daily_summary(ctx.creator.id)

      url = Paths.message_path(ctx.company, ctx.message) |> Paths.to_url()

      assert_email_sent(fn email ->
        assert email.to == [{"", ctx.creator.email}]

        for body <- [email.html_body, email.text_body] do
          assert body =~ "🎉"
          assert body =~ url
        end

        true
      end)
    end

    test "skips a summary queued before the member was removed", ctx do
      ctx = Factory.add_company_member(ctx, :member, has_open_invitation: false, preferences: %{notifications: %{send_daily_summary: true}})
      activity = activity_fixture(author_id: ctx.creator.id, action: "project_created", content: %{"project_id" => ctx.project.id})
      notification_fixture(person_id: ctx.member.id, activity_id: activity.id)

      Oban.Testing.with_testing_mode(:manual, fn ->
        assert :ok = DailySummary.send_daily_summaries()
        assert_enqueued worker: DailySummary, args: %{person_id: ctx.member.id}
        assert {:ok, %{suspended: true}} = Operately.Operations.CompanyMemberRemoving.run(ctx.creator, ctx.member)
        flush_emails()

        assert :ok = perform_job(DailySummary, %{person_id: ctx.member.id})
        refute_email_sent()
      end)
    end

    test "skips when there are no updates in the last 24 hours", ctx do
      with_mocks([
        {OperatelyEmail.Mailers.DigestMailer, [:passthrough], [send_daily_summary: fn _person, _items -> {:ok, :delivered} end]}
      ]) do
        assert :ok = DailySummary.deliver_daily_summary(ctx.creator.id, ~U[2026-04-08 18:00:00Z])
        assert_not_called(OperatelyEmail.Mailers.DigestMailer.send_daily_summary(:_, :_))
      end
    end

    test "sends only updates from the last 24 hours", ctx do
      person = ctx.creator

      recent_activity = activity_fixture(author_id: person.id, action: "project_created", content: %{"project_id" => ctx.project.id})
      old_activity = activity_fixture(author_id: person.id, action: "goal_created", content: %{"goal_id" => ctx.goal.id})

      _recent_notification = notification_at(person.id, recent_activity.id, ~N[2026-04-08 17:00:00])
      _old_notification = notification_at(person.id, old_activity.id, ~N[2026-04-07 16:00:00])

      with_mocks([
        {OperatelyEmail.Mailers.DigestMailer, [:passthrough], [send_daily_summary: fn _person, items ->
          assert length(items) == 1
          assert hd(items).parent_type == :project
          {:ok, :delivered}
        end]}
      ]) do
        assert :ok = DailySummary.deliver_daily_summary(person.id, ~U[2026-04-08 18:00:00Z])
      end
    end

    test "sends grouped summary payload using non-bypassed updates from the last 24 hours", ctx do
      person = ctx.creator

      project_activity = activity_fixture(author_id: person.id, action: "project_created", content: %{"project_id" => ctx.project.id})
      goal_activity = activity_fixture(author_id: person.id, action: "goal_created", content: %{"goal_id" => ctx.goal.id})
      space_activity = activity_fixture(author_id: person.id, action: "space_joining", content: %{"space_id" => ctx.space.id})
      bypass_activity = activity_fixture(author_id: person.id, action: "guest_invited", content: %{"guest_email" => "guest@example.com"})

      _notification1 = notification_at(person.id, project_activity.id, ~N[2026-04-08 09:00:00])
      _notification2 = notification_at(person.id, goal_activity.id, ~N[2026-04-08 10:00:00])
      _notification3 = notification_at(person.id, space_activity.id, ~N[2026-04-08 11:00:00])
      _notification4 = notification_at(person.id, bypass_activity.id, ~N[2026-04-08 12:00:00])

      with_mocks([
        {OperatelyEmail.Mailers.DigestMailer, [:passthrough], [send_daily_summary: fn _person, items ->
          assert length(items) == 3
          assert Enum.any?(items, &(&1.parent_type == :project))
          assert Enum.any?(items, &(&1.parent_type == :goal))
          assert Enum.any?(items, &(&1.parent_type == :space))
          refute Enum.any?(items, &String.contains?(&1.headline, "invited"))
          {:ok, :delivered}
        end]}
      ]) do
        assert :ok = DailySummary.deliver_daily_summary(person.id, ~U[2026-04-08 18:00:00Z])
      end
    end
  end

  test "daily summaries localize each recipient and preserve preferences", ctx do
    ctx = Factory.add_company_member(ctx, :spanish, name: "Spanish Reader", preferences: %{notifications: %{send_daily_summary: true}})
    {:ok, _} = Operately.People.update_person(ctx.spanish, %{language: "es"})
    ctx = Factory.add_company_member(ctx, :french, name: "French Reader", preferences: %{notifications: %{send_daily_summary: true}})
    {:ok, _} = Operately.People.update_person(ctx.french, %{language: "fr"})
    ctx = Factory.add_company_member(ctx, :russian, name: "Russian Reader", preferences: %{notifications: %{send_daily_summary: true}})
    {:ok, _} = Operately.People.update_person(ctx.russian, %{language: "ru"})
    ctx = Factory.add_company_member(ctx, :portuguese, name: "Portuguese Reader", preferences: %{notifications: %{send_daily_summary: true}})
    {:ok, _} = Operately.People.update_person(ctx.portuguese, %{language: "pt-BR"})
    activity = activity_fixture(author_id: ctx.creator.id, action: "project_created", content: %{"project_id" => ctx.project.id})
    for person <- [ctx.creator, ctx.portuguese, ctx.russian, ctx.french, ctx.spanish], do: notification_at(person.id, activity.id, ~N[2026-04-08 17:00:00])
    previous_locale = Gettext.get_locale(OperatelyWeb.Gettext)
    author = Operately.People.Person.short_name(ctx.creator)
    place = ctx.project.name

    for {person, subject, headline} <- [
          {ctx.portuguese, "#{place}: #{author} criou o projeto", "criou o projeto"},
          {ctx.creator, "#{place}: #{author} created the project", "created the project"},
          {ctx.russian, "#{place}: #{author} — проект создан", "проект создан"},
          {ctx.french, "#{place} : #{author} a créé le projet", "a créé le projet"},
          {ctx.spanish, "#{place}: #{author} creó el proyecto", "creó el proyecto"},
          {ctx.portuguese, "#{place}: #{author} criou o projeto", "criou o projeto"}
        ] do
      assert_daily_language(person, subject, headline)
      assert Gettext.get_locale(OperatelyWeb.Gettext) == previous_locale
    end

    assert Operately.People.get_person!(ctx.french.id).language == "fr"
    assert Operately.People.get_person!(ctx.spanish.id).language == "es"
    assert Operately.People.get_person!(ctx.russian.id).language == "ru"
    assert Operately.People.get_person!(ctx.portuguese.id).language == "pt-BR"
  end

  defp insert_summary_recipients(company, count) do
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    accounts =
      for index <- 1..count do
        %{email: "daily-summary-#{index}@example.com", full_name: "Daily Summary Recipient #{index}", inserted_at: now, updated_at: now}
      end

    {^count, accounts} = Repo.insert_all(Account, accounts, returning: [:id, :email, :full_name])

    people =
      Enum.map(accounts, fn account ->
        %{account_id: account.id, company_id: company.id, email: account.email, full_name: account.full_name, inserted_at: now, updated_at: now}
      end)

    {^count, people} = Repo.insert_all(Person, people, returning: [:id])
    Enum.map(people, & &1.id)
  end

  defp scheduled_recipient_ids do
    all_enqueued(worker: DailySummary)
    |> Enum.map(& &1.args["person_id"])
    |> Enum.sort()
  end

  defp schedule_and_capture_queries(now) do
    handler_id = {__MODULE__, make_ref()}
    caller = self()

    :ok = :telemetry.attach(handler_id, [:operately, :repo, :query], &__MODULE__.capture_scheduler_query/4, {caller, handler_id})

    try do
      assert :ok = DailySummary.send_daily_summaries(now)
      collect_scheduler_queries(handler_id)
    after
      :telemetry.detach(handler_id)
    end
  end

  def capture_scheduler_query(_event, _measurements, metadata, {caller, handler_id}) when self() == caller do
    case metadata do
      %{source: "oban_jobs", query: "INSERT" <> _, result: {:ok, %{num_rows: row_count}}} ->
        send(caller, {handler_id, {:job_insert, row_count}})

      %{source: "oban_jobs", query: "INSERT" <> _, result: {:error, _}} ->
        send(caller, {handler_id, {:job_insert, :error}})

      %{query: "SELECT" <> _ = query} ->
        if String.contains?(query, ~s(FROM "people")), do: send(caller, {handler_id, :schedule_select})

      _ ->
        :ok
    end
  end

  def capture_scheduler_query(_event, _measurements, _metadata, _config), do: :ok

  defp collect_scheduler_queries(handler_id) do
    receive do
      {^handler_id, query} -> [query | collect_scheduler_queries(handler_id)]
    after
      0 -> []
    end
  end

  defp assert_daily_language(person, subject, headline) do
    flush_emails()
    assert :ok = DailySummary.deliver_daily_summary(person.id, ~U[2026-04-08 18:00:00Z])
    assert_email_sent(fn email ->
      assert email.to == [{"", person.email}]
      assert email.subject == subject
      assert email.html_body =~ headline
      assert email.text_body =~ headline
      true
    end)
  end

  defp flush_emails do
    receive do
      {:email, _} -> flush_emails()
      {:emails, _} -> flush_emails()
    after
      0 -> :ok
    end
  end

  defp notification_at(person_id, activity_id, inserted_at) do
    notification =
      notification_fixture(
        person_id: person_id,
        activity_id: activity_id,
        should_send_email: true
      )

    from(n in Notification, where: n.id == ^notification.id)
    |> Repo.update_all(set: [inserted_at: inserted_at, updated_at: inserted_at])

    Repo.get!(Notification, notification.id)
  end

  defp seconds_diff(%DateTime{} = left, %DateTime{} = right), do: DateTime.diff(left, right, :second)
  defp seconds_diff(%NaiveDateTime{} = left, %NaiveDateTime{} = right), do: NaiveDateTime.diff(left, right, :second)
  defp seconds_diff(%DateTime{} = left, %NaiveDateTime{} = right), do: seconds_diff(DateTime.to_naive(left), right)
  defp seconds_diff(%NaiveDateTime{} = left, %DateTime{} = right), do: seconds_diff(left, DateTime.to_naive(right))
end
