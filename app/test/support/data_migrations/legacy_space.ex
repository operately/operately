defmodule Operately.Support.DataMigrations.LegacySpace do
  @moduledoc "Recreates the historical groups.deleted_at column in a migration test's sandbox."

  import Ecto.Query
  alias Operately.Repo

  def restore_deletion_column, do: migrate(:down)

  def mark_deleted!(space) do
    from(g in "groups", where: type(g.id, :binary_id) == ^space.id)
    |> Repo.update_all(set: [deleted_at: DateTime.utc_now()])
  end

  def migrate(direction) do
    module = Operately.Repo.Migrations.RemoveSoftDeletionFromSpaces
    unless Code.ensure_loaded?(module), do: Code.require_file("priv/repo/migrations/20261203120114_remove_soft_deletion_from_spaces.exs")
    Ecto.Migration.Runner.run(Repo, Repo.config(), 20_261_203_120_114, module, :forward, direction, direction, log: false)
  end
end
