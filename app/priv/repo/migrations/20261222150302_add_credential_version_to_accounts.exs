defmodule Operately.Repo.Migrations.AddCredentialVersionToAccounts do
  use Ecto.Migration

  def change do
    alter table(:accounts) do
      add :credential_version, :binary_id
    end
  end
end
