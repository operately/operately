defmodule OperatelyEE.AdminApi.Mutations.SendTestSecurityAlert do
  use TurboConnect.Mutation
  use Gettext, backend: OperatelyWeb.Gettext

  alias Operately.AccountRestrictions.AlertEmailWorker
  alias OperatelyEmail.Mailers.BaseMailer

  outputs do
    field :success, :boolean, null: false
  end

  def call(_conn, _inputs) do
    recipients = Operately.SystemSettings.security_alert_settings().recipients

    cond do
      recipients == [] ->
        {:error, :bad_request, gettext("Save at least one recipient before sending a test alert.")}

      not BaseMailer.email_delivery_configured?() ->
        {:error, :bad_request, gettext("Email settings are not configured")}

      String.trim(OperatelyEmail.notification_email_address() || "") == "" ->
        {:error, :bad_request, gettext("Notification email address is not configured")}

      true ->
        AlertEmailWorker.enqueue_test(recipients)
        {:ok, %{success: true}}
    end
  end
end
