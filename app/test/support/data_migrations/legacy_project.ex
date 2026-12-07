defmodule Operately.Support.DataMigrations.LegacyProject do
  @moduledoc "Recreates the historical projects.deleted_at column in a migration test's sandbox."

  import Ecto.Query
  alias Operately.Repo

  def restore_deletion_column, do: migrate(:down)

  def mark_deleted!(project) do
    from(p in "projects", where: type(p.id, :binary_id) == ^project.id)
    |> Repo.update_all(set: [deleted_at: DateTime.utc_now()])
  end

  def migrate(direction) do
    module = Operately.Repo.Migrations.RemoveSoftDeletionFromProjects
    unless Code.ensure_loaded?(module), do: Code.require_file("priv/repo/migrations/20261203010937_remove_soft_deletion_from_projects.exs")
    Ecto.Migration.Runner.run(Repo, Repo.config(), 20_261_203_010_937, module, :forward, direction, direction, log: false)
  end
end
