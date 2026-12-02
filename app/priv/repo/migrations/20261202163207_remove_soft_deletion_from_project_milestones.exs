defmodule Operately.Repo.Migrations.RemoveSoftDeletionFromProjectMilestones do
  use Ecto.Migration

  def up do
    Operately.Data.Change126PurgeDeletedProjectMilestones.run()

    alter table(:project_milestones) do
      remove :deleted_at
    end
  end

  def down do
    alter table(:project_milestones) do
      add :deleted_at, :utc_datetime_usec
    end
  end
end
