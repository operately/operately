defmodule Operately.Repo.Migrations.RemoveSoftDeletionFromSpaces do
  use Ecto.Migration

  def up do
    Operately.Data.Change129PurgeDeletedSpaces.run()

    alter table(:groups) do
      remove :deleted_at
    end
  end

  def down do
    alter table(:groups) do
      add :deleted_at, :utc_datetime_usec
    end
  end
end
