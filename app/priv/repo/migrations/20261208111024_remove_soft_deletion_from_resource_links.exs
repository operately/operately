defmodule Operately.Repo.Migrations.RemoveSoftDeletionFromResourceLinks do
  use Ecto.Migration

  def up do
    Operately.Data.Change131PurgeDeletedResourceLinks.run()

    alter table(:resource_links) do
      remove :deleted_at
    end
  end

  def down do
    alter table(:resource_links) do
      add :deleted_at, :utc_datetime_usec
    end
  end
end
