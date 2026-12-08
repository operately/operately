defmodule Operately.Repo.Migrations.RemoveSoftDeletionFromResourceFolders do
  use Ecto.Migration

  def up do
    execute "LOCK TABLE resource_documents, resource_files, resource_links, resource_folders, resource_nodes IN ACCESS EXCLUSIVE MODE"
    flush()

    Operately.Data.Change134PurgeDeletedResourceFolders.run()

    alter table(:resource_folders) do
      remove :deleted_at
    end

    alter table(:resource_nodes) do
      remove :deleted_at
    end
  end

  def down do
    alter table(:resource_folders) do
      add :deleted_at, :utc_datetime_usec
    end

    alter table(:resource_nodes) do
      add :deleted_at, :utc_datetime_usec
    end
  end
end
