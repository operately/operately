defmodule Operately.Repo.Migrations.UseForeignKeysForDocumentRecoveries do
  use Ecto.Migration

  def change do
    drop unique_index(:document_recoveries, [:person_id, :target])
    create index(:document_recoveries, [:person_id])

    alter table(:document_recoveries) do
      remove :target, :string
    end
  end
end
