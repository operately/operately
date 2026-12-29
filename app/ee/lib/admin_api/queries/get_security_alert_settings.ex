defmodule OperatelyEE.AdminApi.Queries.GetSecurityAlertSettings do
  use TurboConnect.Query

  outputs do
    field :enabled, :boolean, null: false
    field :recipients, list_of(:string), null: false
  end

  def call(_conn, _inputs) do
    {:ok, Operately.SystemSettings.security_alert_settings()}
  end
end
