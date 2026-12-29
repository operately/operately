defmodule Operately.AccountRestrictions.AlertEmailWorkerTest do
  use Operately.DataCase
  use Oban.Testing, repo: Operately.Repo

  import Mock
  import Swoosh.TestAssertions

  alias Operately.{AccountRestrictions, SystemSettings}
  alias Operately.AccountRestrictions.AlertEmailWorker
  alias OperatelyEmail.Mailers.BaseMailer

  setup ctx do
    ctx = Factory.add_account(ctx, :account)
    %{account: ctx.account}
  end

  test "missing settings and saved recipients with alerts off do not enqueue mail", %{account: account} do
    Oban.Testing.with_testing_mode(:manual, fn ->
      {:ok, _} = record(account, :admin_denied, 3)
      {:ok, _} = SystemSettings.upsert(%{security_alert_recipients: ["admin@example.org"]})
      {:ok, _} = record(account, :internal_network_blocked, 2)
      refute_enqueued(worker: AlertEmailWorker)
    end)
  end

  test "each recipient gets one job per decision, even with retries and repeated signals", %{account: account} do
    enable([" Admin@example.org ", "admin@example.org", "team@example.org"])

    Oban.Testing.with_testing_mode(:manual, fn ->
      {:ok, flag} = record(account, :admin_denied, 3)
      {:ok, :duplicate} = AccountRestrictions.record(account, :admin_denied, flag.signal_id, 3)
      # Another instance may have a slightly earlier clock.
      {:ok, _} = AccountRestrictions.record(account, :admin_denied, Ecto.UUID.generate(), 3, now: DateTime.add(flag.occurred_at, -1, :millisecond))
      {:ok, review} = record(account, :distinct_failures, 50)
      {:ok, _} = record(account, :internal_network_blocked, 2)

      expected = for id <- [flag.id, review.id], email <- ["admin@example.org", "team@example.org"], do: %{"event_id" => id, "recipient" => email}
      assert Enum.sort(jobs()) == Enum.sort(expected)
    end)
  end

  test "a denial recorded during a throttle sends one flag without the throttle deadline", %{account: account} do
    enable(["admin@example.org"])

    Oban.Testing.with_testing_mode(:manual, fn ->
      {:ok, throttle} = record(account, :high_volume, 301)
      {:ok, flag} = record(account, :admin_denied, 3)
      assert flag.action == :throttled
      {:ok, _} = AccountRestrictions.record(account, :admin_denied, Ecto.UUID.generate(), 3, now: DateTime.add(throttle.expires_at, 1))

      assert [args] = jobs()
      assert args["event_id"] == flag.id
      assert :ok = perform_job(AlertEmailWorker, args)
      assert_received {:email, email}
      assert email.subject =~ "Flagged for review"
      refute email.text_body =~ "Expires"
    end)
  end

  test "escalating a throttle for distinct failures sends the localized one-minute window", %{account: account} do
    recipient = Factory.setup(%{}).creator
    {:ok, _} = Operately.People.update_person(recipient, %{language: "es"})
    enable([recipient.email])

    Oban.Testing.with_testing_mode(:manual, fn ->
      {:ok, _} = record(account, :high_volume, 301)
      refute_enqueued(worker: AlertEmailWorker)
      {:ok, stronger} = record(account, :distinct_failures, 50)
      assert [args] = jobs()
      assert args["event_id"] == stronger.id
      assert :ok = perform_job(AlertEmailWorker, args)
      assert_received {:email, email}
      assert email.html_body =~ "1 minuto"
      assert email.text_body =~ "1 minuto"
    end)
  end

  test "a ban alerts once and manual reasons are kept out of jobs and emails", ctx do
    admin = admin(ctx)
    enable(["team@example.org"])
    secret = "https://private.example.org/?token=private"

    Oban.Testing.with_testing_mode(:manual, fn ->
      {:ok, first} = record(ctx.account, :distinct_failures, 50)
      {:ok, _} = AccountRestrictions.review(ctx.account, {:confirm, first.incident_id}, admin, secret)
      refute_enqueued(worker: AlertEmailWorker)
      {:ok, second} = record(ctx.account, :distinct_failures, 50)
      {:ok, ban} = AccountRestrictions.review(ctx.account, {:confirm, second.incident_id}, admin, secret)

      assert [args] = jobs()
      assert args == %{"event_id" => ban.id, "recipient" => "team@example.org"}
      assert :ok = perform_job(AlertEmailWorker, args)

      assert_email_sent(fn email ->
        assert email.subject =~ "Banned"

        for body <- [email.html_body, email.text_body] do
          refute body =~ "private"
          assert body =~ ctx.account.id
        end

        true
      end)
    end)
  end

  test "a manual suspension sends only the decision, even after restoration", ctx do
    admin = admin(ctx)
    enable(["team@example.org"])

    Oban.Testing.with_testing_mode(:manual, fn ->
      {:ok, _} = AccountRestrictions.review(ctx.account, :suspend, admin, "confidential reason")
      snapshot = AccountRestrictions.restore_snapshot(ctx.account)
      {:ok, _} = AccountRestrictions.review(ctx.account, {:restore, snapshot}, admin, "Resolved")
      assert [args] = jobs()
      assert :ok = perform_job(AlertEmailWorker, args)

      assert_email_sent(fn email ->
        assert email.text_body =~ "Manual suspension"
        refute email.html_body =~ "confidential"
        refute email.text_body =~ "confidential"
        true
      end)
    end)
  end

  test "retries a failed delivery independently and rechecks current recipients", %{account: account} do
    enable(["first@example.org", "second@example.org"])

    Oban.Testing.with_testing_mode(:manual, fn ->
      {:ok, _} = record(account, :admin_denied, 3)
      [first, second] = jobs() |> Enum.sort_by(& &1["recipient"])
      assert :ok = perform_job(AlertEmailWorker, first)
      assert_email_sent(to: "first@example.org")

      with_mock BaseMailer, [:passthrough], deliver_now: fn _ -> {:error, :smtp_unavailable} end do
        assert {:error, _} = perform_job(AlertEmailWorker, second)
      end

      enable(["first@example.org"])
      assert :ok = perform_job(AlertEmailWorker, second)
      {:ok, _} = SystemSettings.upsert(%{security_alerts_enabled: false})
      assert :ok = perform_job(AlertEmailWorker, first)
      assert_no_email_sent()
    end)
  end

  test "an unconfigured mailer leaves suspension in force without sending", %{account: account} do
    enable(["team@example.org"])

    Oban.Testing.with_testing_mode(:manual, fn ->
      {:ok, _} = record(account, :internal_network_blocked, 2)
      [args] = jobs()

      with_mock BaseMailer, [:passthrough], email_delivery_configured?: fn -> false end do
        assert :ok = perform_job(AlertEmailWorker, args)
        assert_no_email_sent()
      end

      assert {:error, :forbidden} = AccountRestrictions.check_access(account)
    end)
  end

  test "each address gets its own language, decision details and account review link", ctx do
    recipient = Factory.setup(%{}).creator
    {:ok, _} = Operately.People.update_person(recipient, %{language: "pt-BR"})
    enable([recipient.email, "team@example.org"])
    locale = Gettext.get_locale(OperatelyWeb.Gettext)

    Oban.Testing.with_testing_mode(:manual, fn ->
      {:ok, event} = record(ctx.account, :internal_network_blocked, 2)
      url = OperatelyWeb.Paths.to_url("/admin?tab=accounts&review=#{ctx.account.id}")
      expiry = event.expires_at |> DateTime.to_time() |> Time.truncate(:second) |> Time.to_iso8601()
      assert length(jobs()) == 2

      for args <- jobs() do
        address = args["recipient"]
        assert :ok = perform_job(AlertEmailWorker, args)
        assert Gettext.get_locale(OperatelyWeb.Gettext) == locale
        assert_received {:email, email}
        assert email.to == [{"", address}]
        assert email.text_body =~ url
        assert Floki.attribute(Floki.parse_document!(email.html_body), "a", "href") == [url]

        {subject, rule, window} =
          if address == recipient.email do
            {"Conta suspensa", "Acesso à rede interna bloqueado", "5 minutos"}
          else
            {"Suspended", "Internal network access blocked", "5 minutes"}
          end

        assert email.subject =~ subject

        for body <- [email.html_body, email.text_body] do
          assert body =~ rule
          assert body =~ window
          assert body =~ expiry
          assert body =~ "UTC"
        end
      end
    end)
  end

  test "a queue failure cannot roll back a suspension or credential revocation", %{account: account} do
    enable(["admin@example.org"])
    session = Operately.People.generate_account_session_token(account)

    with_mock Oban, [:passthrough], insert_all: fn _ -> raise "unavailable" end do
      {:ok, event} = record(account, :internal_network_blocked, 2)
      assert event.action == :suspended
      assert_called(Oban.insert_all(:_))
    end

    assert {:error, :forbidden} = AccountRestrictions.check_access(account)
    refute Operately.People.get_account_by_session_token(session)
  end

  defp jobs, do: all_enqueued(worker: AlertEmailWorker) |> Enum.map(& &1.args)

  defp record(account, kind, count), do: AccountRestrictions.record(account, kind, Ecto.UUID.generate(), count)

  defp enable(emails) do
    {:ok, _} = SystemSettings.upsert(%{security_alerts_enabled: true, security_alert_recipients: emails})
  end

  defp admin(ctx) do
    ctx = Factory.add_account(ctx, :admin)
    {:ok, admin} = Operately.People.Account.promote_to_admin(ctx.admin)
    admin
  end
end
