defmodule OperatelyEmail.Emails.SecurityAlertEmail do
  use Gettext, backend: OperatelyWeb.Gettext

  import Swoosh.Email
  import OperatelyEmail.Mailers.NotificationMailer, only: [html: 2, text: 2]

  alias Operately.I18n.AccountLanguage
  alias OperatelyWeb.Paths
  alias OperatelyEmail.Mailers.BaseMailer

  def send(recipient, event) do
    AccountLanguage.with_locale(recipient, fn ->
      assigns = assigns(event)

      new()
      |> to(recipient)
      |> from({"Operately", OperatelyEmail.notification_email_address()})
      |> subject(assigns.subject)
      |> html_body(html("security_alert", assigns))
      |> text_body(text("security_alert", assigns))
      |> BaseMailer.deliver_now()
    end)
  end

  defp assigns(:test) do
    %{
      subject: gettext("Test security alert from Operately"),
      account_id: "00000000-0000-0000-0000-000000000000",
      rule: rule(:admin_denied),
      count: 3,
      window: window(:admin_denied),
      expires_at: nil,
      url: Paths.to_url("/admin?tab=accounts")
    }
  end

  defp assigns(event) do
    %{
      subject: gettext("Operately security alert — %{action}", action: action(event.action)),
      account_id: event.account_id,
      rule: rule(event.kind),
      count: event.count,
      window: window(event.kind),
      expires_at: expiry(event.expires_at),
      url: Paths.to_url("/admin?tab=accounts&review=#{event.account_id}")
    }
  end

  defp expiry(nil), do: nil

  defp expiry(datetime) do
    date = OperatelyEmail.DateFormatting.format(datetime)
    time = datetime |> DateTime.to_time() |> Time.truncate(:second) |> Time.to_iso8601()
    gettext("%{date} at %{time} UTC", date: date, time: time)
  end

  defp action(:none), do: gettext("Flagged for review")
  defp action(:restricted), do: gettext("Restricted")
  defp action(:suspended), do: gettext("Suspended")
  defp action(:pending_review), do: gettext("Suspended pending review")
  defp action(:banned), do: gettext("Banned")

  defp rule(:admin_denied), do: gettext("Site admin access denied")
  defp rule(:internal_network_blocked), do: gettext("Internal network access blocked")
  defp rule(:distinct_failures), do: gettext("Distinct failed requests")
  defp rule(:suspend), do: gettext("Manual suspension")
  defp rule(:confirm), do: gettext("Abuse confirmed")

  defp window(:distinct_failures), do: ngettext("1 minute", "%{count} minutes", 1)
  defp window(kind) when kind in [:admin_denied, :internal_network_blocked], do: gettext("5 minutes")
  defp window(_), do: nil
end
