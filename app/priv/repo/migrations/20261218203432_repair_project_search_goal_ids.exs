defmodule Operately.Repo.Migrations.RepairProjectSearchGoalIds do
  use Ecto.Migration

  def up, do: Operately.Data.Change139RepairProjectSearchGoalIds.run()
  def down, do: :ok
end
