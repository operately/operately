defmodule Operately.Repo.Migrations.RemoveSoftDeletionFromProjects do
  use Ecto.Migration

  def up do
    Operately.Data.Change127PurgeDeletedProjects.run()

    alter table(:projects) do
      remove :deleted_at
    end
  end

  def down do
    alter table(:projects) do
      add :deleted_at, :utc_datetime_usec
    end
  end
end
