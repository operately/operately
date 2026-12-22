defmodule OperatelyEmail.Emails.WelcomeEmail do
  use Gettext, backend: OperatelyWeb.Gettext

  import Swoosh.Email

  alias Operately.I18n.AccountLanguage
  alias OperatelyEmail.Mailers.{BaseMailer, NotificationMailer}
  alias OperatelyWeb.Paths

  def send(account) do
    AccountLanguage.with_locale(account, fn ->
      new()
      |> to(account.email)
      |> from({"Operately", OperatelyEmail.notification_email_address()})
      |> reply_to("support@operately.com")
      |> subject(gettext("Welcome to Operately"))
      |> text_body(NotificationMailer.text("welcome", %{app_url: Paths.to_url("/")}))
      |> put_provider_option(:tracking_settings, %{click_tracking: %{enable: false, enable_text: false}})
      |> BaseMailer.deliver_now()
    end)
  end
end
