defmodule Operately.Repo.Migrations.AddSecurityAlertsToSystemSettings do
  use Ecto.Migration

  def change do
    alter table(:system_settings) do
      add :security_alerts_enabled, :boolean, null: false, default: false
      add :security_alert_recipients, {:array, :string}, null: false, default: []
    end
  end
end
