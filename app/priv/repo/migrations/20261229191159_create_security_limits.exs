defmodule Operately.Repo.Migrations.CreateSecurityLimits do
  use Ecto.Migration

  def change do
    create table(:security_limits, primary_key: false) do
      add :id, :integer, primary_key: true
      add :version, :bigint, null: false, default: 1
      add :requests_per_ip, :integer, null: false, default: 1_200
      add :requests_per_account, :integer, null: false, default: 300
      add :distinct_failures, :integer, null: false, default: 50
      add :admin_denials, :integer, null: false, default: 3
      add :internal_network_blocks, :integer, null: false, default: 2
    end

    create constraint(:security_limits, :single_site, check: "id = 1")

    execute "INSERT INTO security_limits (id) VALUES (1)", "DELETE FROM security_limits"
  end
end
