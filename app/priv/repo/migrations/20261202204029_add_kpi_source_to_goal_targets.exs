defmodule Operately.Repo.Migrations.AddKpiSourceToGoalTargets do
  use Ecto.Migration

  def change do
    alter table(:targets) do
      add :kpi_id, references(:kpis, type: :binary_id, on_delete: :nilify_all)
      add :baseline_period, :date
    end

    create index(:targets, [:kpi_id], where: "kpi_id IS NOT NULL")

    create constraint(:targets, :targets_kpi_baseline_required,
      check: ~s[(kpi_id IS NULL AND baseline_period IS NULL) OR (baseline_period IS NOT NULL AND "from" IS NOT NULL AND unit IS NOT NULL)]
    )
  end
end
