defmodule Operately.Repo.Migrations.RemoveFolderFromDocumentRecoveries do
  use Ecto.Migration

  def change do
    drop index(:document_recoveries, [:folder_id])

    alter table(:document_recoveries) do
      remove :folder_id, references(:resource_folders, type: :binary_id, on_delete: :delete_all)
    end
  end
end
