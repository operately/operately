defmodule Operately.Repo.Migrations.AddClosingReadingToGoalTargets do
  use Ecto.Migration

  def change do
    alter table(:targets) do
      add :closing_value, :float
      add :closing_period, :date
    end
  end
end
