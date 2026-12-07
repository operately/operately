defmodule Operately.Repo.Migrations.RemoveSoftDeletionFromMessages do
  use Ecto.Migration

  def up do
    Operately.Data.Change130PurgeDeletedMessages.run()

    alter table(:messages) do
      remove :deleted_at
    end
  end

  def down do
    alter table(:messages) do
      add :deleted_at, :utc_datetime_usec
    end
  end
end
