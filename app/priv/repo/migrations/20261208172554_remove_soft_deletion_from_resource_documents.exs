defmodule Operately.Repo.Migrations.RemoveSoftDeletionFromResourceDocuments do
  use Ecto.Migration

  def up do
    # Take the column removal lock before reading deletion markers or touching search entries.
    execute "LOCK TABLE resource_documents IN ACCESS EXCLUSIVE MODE"
    flush()

    Operately.Data.Change133PurgeDeletedResourceDocuments.run()

    alter table(:resource_documents) do
      remove :deleted_at
    end
  end

  def down do
    alter table(:resource_documents) do
      add :deleted_at, :utc_datetime_usec
    end
  end
end
