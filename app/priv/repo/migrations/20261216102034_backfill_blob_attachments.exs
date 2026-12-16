defmodule Operately.Repo.Migrations.BackfillBlobAttachments do
  use Ecto.Migration

  # Release parent locks as soon as each batch commits.
  @disable_ddl_transaction true

  def up, do: Operately.Data.Change137BackfillBlobAttachments.run()
  def down, do: :ok
end
