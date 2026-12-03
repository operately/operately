defmodule Operately.Repo.Migrations.RemoveSoftDeletionFromGoals do
  use Ecto.Migration

  def up do
    Operately.Data.Change128PurgeDeletedGoals.run()

    alter table(:goals) do
      remove :deleted_at
    end
  end

  def down do
    alter table(:goals) do
      add :deleted_at, :utc_datetime_usec
    end
  end
end
