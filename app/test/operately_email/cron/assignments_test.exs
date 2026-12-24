defmodule OperatelyEmail.Cron.AssignmentsTest do
  use Operately.DataCase

  import ExUnit.CaptureLog
  import Mock
  import Swoosh.TestAssertions

  alias Operately.Assignments.{Assignment, Loader}
  alias Operately.People.Person
  alias Operately.Support.Factory
  alias OperatelyEmail.Cron.Assignments
  alias OperatelyEmail.Mailers.BaseMailer

  describe "send_mode/1" do
    test "uses baseline assignment digests on workdays" do
      assert Assignments.send_mode(~D[2026-06-01]) == :baseline_and_reminders
    end

    test "uses explicit reminders only on weekends" do
      assert Assignments.send_mode(~D[2026-06-06]) == :explicit_reminders_only
    end
  end

  describe "send_assignments/1" do
    test "uses only two recipient reads when no digests are due" do
      ctx = Factory.setup(%{})

      with_mock Loader, load: fn _, _ -> [] end do
        single_recipient_reads = recipient_reads()
        assert_called_exactly(Loader.load(:_, :_), 1)

        ctx |> Factory.add_company_member(:second) |> Factory.add_company_member(:third)

        several_recipient_reads = recipient_reads()
        assert_called_exactly(Loader.load(:_, :_), 4)

        expected_reads = %{selection: 1, joined_refresh: 1}
        assert {single_recipient_reads, several_recipient_reads} == {expected_reads, expected_reads}
      end
    end

    test "refreshes 101 recipients in two batches and delivers each digest in selection order" do
      ctx = Factory.setup(%{})

      members =
        for index <- 1..100 do
          Factory.add_company_member(ctx, :member, name: "Member #{index}").member
        end

      recipient_emails = Map.new([ctx.creator | members], &{&1.id, &1.email})
      assignment = review_assignment()

      with_mocks [
        {Loader, [], load: fn _, _ -> [assignment] end},
        {Repo, [:passthrough],
         all: fn query ->
           people = :meck.passthrough([query])

           cond do
             recipient_selection?(query) ->
               selected = Enum.sort_by(people, & &1.id, :desc)
               send(self(), {:selected_recipients, Enum.map(selected, & &1.id)})
               selected

             match?(%Ecto.Query{from: %{source: {"people", Person}}, joins: [%{qual: :left}]}, query) ->
               # Return refreshed rows in a different order from the selection.
               Enum.sort_by(people, & &1.id)

             true ->
               people
           end
         end}
      ] do
        assert recipient_reads() == %{selection: 1, joined_refresh: 2, people: 101}
      end

      assert_received {:selected_recipients, selected_ids}
      assert Enum.sort(selected_ids) == Enum.sort(Map.keys(recipient_emails))

      for id <- selected_ids do
        assert_received {:email, %Swoosh.Email{to: [{_, delivered_email}]}}
        assert delivered_email == Map.fetch!(recipient_emails, id)
      end

      assert_no_email_sent()
    end

    test "skips a recipient suspended after selection and sends the localized digest to the current address" do
      ctx = Factory.setup(%{}) |> Factory.add_company_member(:recipient, language: "pt-BR")
      current_email = "current@example.com"
      assignment = review_assignment()

      with_mocks [
        {Loader, [], load: fn _, _ -> [assignment] end},
        {Repo, [:passthrough],
         all: fn query ->
           people = :meck.passthrough([query])

           if recipient_selection?(query) do
             send(self(), {:selected_recipients, Enum.map(people, & &1.id)})
             ctx.creator |> change(suspended: true) |> Repo.update!()
             ctx.recipient |> change(email: current_email, language: "en") |> Repo.update!()
           end

           people
         end}
      ] do
        assert :ok = Assignments.send_assignments()
      end

      assert_received {:selected_recipients, ids}
      assert Enum.sort(ids) == Enum.sort([ctx.creator.id, ctx.recipient.id])

      assert_email_sent(
        to: current_email,
        subject: "#{ctx.company.name}: Seu trabalho para hoje",
        html_body: ~r/Revisar check-in semanal/,
        text_body: ~r/Revisar check-in semanal/
      )

      refute_email_sent()
    end

    test "rechecks membership and address after loading assignments" do
      ctx = Factory.setup(%{}) |> Factory.add_company_member(:recipient)
      current_email = "updated@example.com"

      with_mock Loader,
        load: fn person, _ ->
          changes = if person.id == ctx.recipient.id, do: [suspended: true], else: [email: current_email]
          person |> change(changes) |> Repo.update!()
          [review_assignment()]
        end do
        assert :ok = Assignments.send_assignments()
      end

      assert Repo.reload(ctx.recipient).suspended
      assert_email_sent(to: current_email)
      refute_email_sent()
    end

    test "logs each delivery error returned by the mailer and continues" do
      ctx = Factory.setup(%{}) |> Factory.add_company_member(:second)

      with_mocks [
        {Loader, [], load: fn _, _ -> [review_assignment()] end},
        {BaseMailer, [], deliver_now: fn _ -> {:error, :smtp_unavailable} end}
      ] do
        log = capture_log(fn -> assert :ok = Assignments.send_assignments() end)
        assert log =~ ctx.creator.id
        assert log =~ ctx.second.id
        assert log =~ "smtp_unavailable"
      end
    end

    test "logs a recipient's error and sends the next recipient's digest" do
      Factory.setup(%{}) |> Factory.add_company_member(:second)
      assignment = review_assignment()
      send(self(), :fail_next_recipient)

      with_mock Loader,
        load: fn person, _ ->
          send(self(), {:attempted_recipient, person.email})

          receive do
            :fail_next_recipient -> raise "assignment load failed"
          after
            0 -> [assignment]
          end
        end do
        log = capture_log(fn -> assert :ok = Assignments.send_assignments() end)
        assert log =~ "Error in OperatelyEmail.Cron.Assignments"
        assert log =~ "assignment load failed"
      end

      assert_received {:attempted_recipient, first_email}
      assert_received {:attempted_recipient, second_email}
      assert first_email != second_email
      assert_email_sent(to: second_email)
      refute_email_sent()
    end

    test "logs a recipient's assignment load timeout and sends the next recipient's digest" do
      Factory.setup(%{}) |> Factory.add_company_member(:second)
      assignment = review_assignment()
      send(self(), :timeout_next_recipient)

      log =
        with_mock Loader,
          load: fn person, _ ->
            send(self(), {:attempted_recipient, person.id, person.email})

            receive do
              :timeout_next_recipient -> exit(:timeout)
            after
              0 -> [assignment]
            end
          end do
          capture_log([level: :error], fn -> assert :ok = Assignments.send_assignments() end)
        end

      assert_received {:attempted_recipient, first_id, first_email}
      assert_received {:attempted_recipient, _second_id, second_email}
      assert first_email != second_email
      assert log =~ "#{first_id}: :assignment_load_timeout"
      assert_email_sent(to: second_email)
      refute_email_sent()
    end
  end

  describe "people_who_want_assignment_emails/0" do
    setup do
      ctx =
        %{}
        |> Factory.setup()
        |> Factory.add_company_member(:enabled_member)
        |> Factory.add_company_member(:disabled_member, preferences: %{notifications: %{notify_about_assignments: false}})
        |> Factory.add_company_member(:suspended_member, suspended: true)
        |> Factory.add_company_member(:removed_member, suspended_at: DateTime.utc_now())

      {:ok, no_account_member} =
        Operately.People.create_person(%{
          company_id: ctx.company.id,
          full_name: "No Account Member",
          preferences: %{notifications: %{notify_about_assignments: true}}
        })

      {:ok, Map.put(ctx, :no_account_member, no_account_member)}
    end

    test "returns only people with account emails and assignment emails enabled", ctx do
      people = Assignments.people_who_want_assignment_emails()

      assert MapSet.new(Enum.map(people, & &1.id)) == MapSet.new([ctx.creator.id, ctx.enabled_member.id])
      refute Enum.any?(people, &(&1.id == ctx.disabled_member.id))
      refute Enum.any?(people, &(&1.id == ctx.no_account_member.id))
      assert Enum.all?(people, &Ecto.assoc_loaded?(&1.account))
      assert Enum.all?(people, &Ecto.assoc_loaded?(&1.company))
    end

    test "treats missing notifications preferences as enabled", ctx do
      ctx.enabled_member
      |> Ecto.Changeset.change(%{preferences: nil})
      |> Repo.update!()

      people = Assignments.people_who_want_assignment_emails()

      assert MapSet.new(Enum.map(people, & &1.id)) == MapSet.new([ctx.creator.id, ctx.enabled_member.id])
    end
  end

  defp recipient_selection?(query) do
    match?(%Ecto.Query{from: %{source: {"people", Person}}, joins: [%{qual: :inner}]}, query)
  end

  defp recipient_reads do
    handler_id = {__MODULE__, make_ref()}
    caller = self()

    :telemetry.attach(
      handler_id,
      [:operately, :repo, :query],
      fn _, _, metadata, _ ->
        if self() == caller and metadata.source in ["people", "accounts", "companies"] and String.starts_with?(metadata.query, "SELECT") do
          send(caller, {:recipient_read, handler_id, recipient_read(metadata)})
        end
      end,
      nil
    )

    try do
      assert :ok = Assignments.send_assignments()
      collect_recipient_reads(handler_id) |> Enum.frequencies()
    after
      :telemetry.detach(handler_id)
    end
  end

  defp recipient_read(%{source: "people", query: query}) do
    cond do
      String.contains?(query, ~s(JOIN "accounts")) -> :selection
      String.contains?(query, ~s(LEFT OUTER JOIN "companies")) -> :joined_refresh
      true -> :people
    end
  end

  defp recipient_read(%{source: source}), do: source

  defp collect_recipient_reads(handler_id) do
    receive do
      {:recipient_read, ^handler_id, read} -> [read | collect_recipient_reads(handler_id)]
    after
      0 -> []
    end
  end

  defp review_assignment do
    %Assignment{
      resource_id: Ecto.UUID.generate(),
      name: "Weekly check-in",
      due: Date.utc_today(),
      type: :check_in,
      role: :reviewer,
      path: "/check-in",
      origin: %Assignment.Origin{id: Ecto.UUID.generate(), name: "Sample project", type: :project, path: "/project"}
    }
  end
end
