defmodule OperatelyEE.AdminApi.Mutations.UpdateSecurityAlertSettings do
  use TurboConnect.Mutation
  use Gettext, backend: OperatelyWeb.Gettext

  alias Operately.SystemSettings

  inputs do
    field :expected_enabled, :boolean, null: false
    field :expected_recipients, list_of(:string), null: false
    field :enabled, :boolean, null: false
    field :recipients, list_of(:string), null: false
  end

  outputs do
    field :enabled, :boolean, null: false
    field :recipients, list_of(:string), null: false
  end

  def call(_conn, inputs) do
    expected = %{enabled: inputs.expected_enabled, recipients: inputs.expected_recipients}
    attrs = %{security_alerts_enabled: inputs.enabled, security_alert_recipients: inputs.recipients}

    case SystemSettings.update_security_alert_settings(expected, attrs) do
      {:ok, settings} ->
        {:ok, %{enabled: settings.security_alerts_enabled, recipients: settings.security_alert_recipients}}

      {:error, :changed} ->
        {:error, :bad_request, gettext("The content has changed. Refresh and try again.")}

      {:error, _} ->
        {:error, :bad_request, gettext("Enter valid email addresses for security alerts.")}
    end
  end
end
