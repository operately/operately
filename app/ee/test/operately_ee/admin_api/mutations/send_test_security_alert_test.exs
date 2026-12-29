defmodule OperatelyEE.AdminApi.Mutations.SendTestSecurityAlertTest do
  use OperatelyWeb.TurboCase
  use Oban.Testing, repo: Operately.Repo

  import Mock
  import Swoosh.TestAssertions

  alias Operately.AccountRestrictions.{AlertEmailWorker, Incident}
  alias Operately.SystemSettings
  alias OperatelyEmail.Mailers.BaseMailer

  setup ctx do
    on_exit(&SystemSettings.Cache.clear/0)
    ctx = Factory.add_account(ctx, :account)
    {:ok, _} = Operately.People.Account.promote_to_admin(ctx.account)
    ctx |> Factory.reload(:account) |> Factory.log_in_account(:account)
  end

  test "only site admins can send a test alert", ctx do
    user = ctx |> Factory.add_account(:user) |> Factory.log_in_account(:user)
    assert {401, _} = admin_mutation(user.conn, :send_test_security_alert, %{})
  end

  test "reports missing recipients and email configuration before queueing", ctx do
    assert {400, _} = admin_mutation(ctx.conn, :send_test_security_alert, %{})
    {:ok, _} = SystemSettings.upsert(%{security_alert_recipients: ["team@example.org"]})

    with_mock BaseMailer, [:passthrough], email_delivery_configured?: fn -> false end do
      assert {400, %{message: "Email settings are not configured"}} = admin_mutation(ctx.conn, :send_test_security_alert, %{})
    end

    refute_enqueued(worker: AlertEmailWorker)
  end

  test "a test uses the latest sender even if another instance changed the provider", ctx do
    {:ok, _} = SystemSettings.upsert(%{security_alert_recipients: ["team@example.org"], email_config: %{notification_email: "first@example.org"}})

    Oban.Testing.with_testing_mode(:manual, fn ->
      assert {200, %{success: true}} = admin_mutation(ctx.conn, :send_test_security_alert, %{})
      [job] = all_enqueued(worker: AlertEmailWorker)
      assert OperatelyEmail.notification_email_address() == "first@example.org"
      {:ok, _} = SystemSettings.upsert(%{email_config: %{notification_email: "latest@example.org"}})
      assert :ok = perform_job(AlertEmailWorker, job.args)
      assert_email_sent(from: {"Operately", "latest@example.org"})
    end)
  end

  test "sends samples while alerts are off and skips removed recipients without recording incidents", ctx do
    {:ok, _} = SystemSettings.upsert(%{security_alert_recipients: ["team@example.org", "removed@example.org"]})

    Oban.Testing.with_testing_mode(:manual, fn ->
      assert {200, %{success: true}} = admin_mutation(ctx.conn, :send_test_security_alert, %{})
      jobs = all_enqueued(worker: AlertEmailWorker)
      assert length(jobs) == 2
      {:ok, _} = SystemSettings.upsert(%{security_alert_recipients: ["team@example.org"]})
      for job <- jobs, do: assert(:ok = perform_job(AlertEmailWorker, job.args))

      assert_received {:email, email}
      assert email.to == [{"", "team@example.org"}]
      assert email.subject =~ "Test"
      assert email.html_body =~ email.subject
      assert email.text_body =~ email.subject
      assert_no_email_sent()
      refute Repo.exists?(Incident)
      refute SystemSettings.get().security_alerts_enabled
    end)
  end
end
