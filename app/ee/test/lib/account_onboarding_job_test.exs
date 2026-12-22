defmodule OperatelyEE.AccountOnboardingJobTest do
  use Operately.DataCase
  import Mock
  import Swoosh.TestAssertions

  alias OperatelyEE.AccountOnboardingJob
  alias OperatelyEmail.Mailers.BaseMailer

  setup ctx do
    ctx = Factory.setup(ctx) |> Factory.add_account(:account)

    current = Application.get_env(:operately, :send_onboarding_emails)
    Application.put_env(:operately, :send_onboarding_emails, true)

    on_exit(fn ->
      Application.put_env(:operately, :send_onboarding_emails, current)
    end)

    {:ok, ctx}
  end

  test "sends one plain-text welcome email to the new account", ctx do
    assert :ok = perform(ctx.account.id)

    assert_email_sent(fn email ->
      assert email.to == [{"", ctx.account.email}]
      assert email.from == {"Operately", OperatelyEmail.notification_email_address()}
      assert email.reply_to == {"", "support@operately.com"}
      assert email.subject == "Welcome to Operately"

      assert email.text_body == """
             Hi there,

             Thanks for giving Operately a try. We’re a small team building it in the open, and we’re glad you found us.

             If you’re wondering where to start, just reply to this email and tell us a little about how your team works. We’d love to help you get set up.

             Open Operately — #{OperatelyWeb.Paths.to_url("/")}
             Help Center — https://operately.com/help/

             — The Operately team
             """

      assert is_nil(email.html_body)
    end)

    refute_email_sent()
  end

  test "uses the account language and restores the worker locale", ctx do
    {:ok, person} = Operately.People.update_person(ctx.creator, %{language: "de"})
    previous = Gettext.get_locale(OperatelyWeb.Gettext)

    assert :ok = perform(person.account_id)

    assert_email_sent(fn email ->
      assert email.subject == "Willkommen bei Operately"
      assert email.text_body =~ "antworte einfach auf diese E-Mail"
    end)

    assert Gettext.get_locale(OperatelyWeb.Gettext) == previous
  end

  test "discards permanent SendGrid errors", ctx do
    with_mock BaseMailer, deliver_now: fn _ -> {:error, {403, "forbidden"}} end do
      assert {:discard, reason} = perform(ctx.account.id)
      assert reason =~ "403"
    end
  end

  test "retries transient delivery failures", ctx do
    for reason <- [{408, "timeout"}, {429, "rate limited"}, {503, "unavailable"}, :timeout] do
      with_mock BaseMailer, deliver_now: fn _ -> {:error, reason} end do
        assert {:error, ^reason} = perform(ctx.account.id)
      end
    end
  end

  test "discards the job when the account no longer exists" do
    assert {:discard, "account_not_found"} = perform(Ecto.UUID.generate())
    refute_email_sent()
  end

  test "does not send when onboarding emails are disabled", ctx do
    Application.put_env(:operately, :send_onboarding_emails, false)

    assert :ok = perform(ctx.account.id)
    refute_email_sent()
  end

  defp perform(account_id) do
    AccountOnboardingJob.perform(%{args: %{"account_id" => account_id}})
  end
end
