defmodule OperatelyEE.AdminApi.Mutations.UpdateSecurityAlertSettings do
  use TurboConnect.Mutation
  use Gettext, backend: OperatelyWeb.Gettext

  inputs do
    field :enabled, :boolean, null: false
    field :recipients, list_of(:string), null: false
  end

  outputs do
    field :enabled, :boolean, null: false
    field :recipients, list_of(:string), null: false
  end

  def call(_conn, inputs) do
    case Operately.SystemSettings.upsert(%{security_alerts_enabled: inputs.enabled, security_alert_recipients: inputs.recipients}) do
      {:ok, settings} ->
        {:ok, %{enabled: settings.security_alerts_enabled, recipients: settings.security_alert_recipients}}

      {:error, _} ->
        {:error, :bad_request, gettext("Enter valid email addresses for security alerts.")}
    end
  end
end
