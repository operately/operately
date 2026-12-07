defmodule Operately.Repo.Migrations.AddDesktopDeviceHashToAccountTokens do
  use Ecto.Migration

  def change do
    alter table(:accounts_tokens) do
      add :desktop_device_hash, :binary
    end

    create unique_index(:accounts_tokens, [:desktop_device_hash, :account_id])
  end
end
