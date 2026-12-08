defmodule Operately.Repo.Migrations.RemoveGoalIdFromKpis do
  use Ecto.Migration

  def change do
    drop index(:kpis, [:goal_id])

    alter table(:kpis) do
      remove :goal_id, references(:goals, type: :binary_id, on_delete: :nilify_all)
    end
  end
end
