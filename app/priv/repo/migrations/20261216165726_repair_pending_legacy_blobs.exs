defmodule Operately.Repo.Migrations.RepairPendingLegacyBlobs do
  use Ecto.Migration

  # Release parent locks as soon as each batch commits.
  @disable_ddl_transaction true

  def up, do: Operately.Data.Change138RepairPendingLegacyBlobs.run()
  def down, do: :ok
end
