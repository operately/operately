defmodule Operately.Support.DataMigrations.LegacyGoal do
  @moduledoc "Recreates the historical goals.deleted_at column in a migration test's sandbox."

  import Ecto.Query
  alias Operately.Repo

  def restore_deletion_column, do: migrate(:down)

  def mark_deleted!(goal) do
    from(g in "goals", where: type(g.id, :binary_id) == ^goal.id)
    |> Repo.update_all(set: [deleted_at: DateTime.utc_now()])
  end

  def migrate(direction) do
    module = Operately.Repo.Migrations.RemoveSoftDeletionFromGoals
    unless Code.ensure_loaded?(module), do: Code.require_file("priv/repo/migrations/20261203102554_remove_soft_deletion_from_goals.exs")
    Ecto.Migration.Runner.run(Repo, Repo.config(), 20_261_203_102_554, module, :forward, direction, direction, log: false)
  end
end
