defmodule Operately.Repo.Migrations.RemoveSoftDeletionFromResourceFiles do
  use Ecto.Migration

  def up do
    Operately.Data.Change132PurgeDeletedResourceFiles.run()

    alter table(:resource_files) do
      remove :deleted_at
    end
  end

  def down do
    alter table(:resource_files) do
      add :deleted_at, :utc_datetime_usec
    end
  end
end
