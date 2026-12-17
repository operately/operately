defmodule Operately.Repo.Migrations.CreateDocumentRecoveries do
  use Ecto.Migration

  def change do
    create table(:document_recoveries, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :person_id, references(:people, type: :binary_id, on_delete: :delete_all), null: false
      add :document_id, references(:resource_documents, type: :binary_id, on_delete: :delete_all)
      add :resource_hub_id, references(:resource_hubs, type: :binary_id, on_delete: :delete_all)
      add :folder_id, references(:resource_folders, type: :binary_id, on_delete: :delete_all)
      add :target, :string, null: false
      add :revision, :string, null: false
      add :snapshot, :text, null: false
      timestamps()
    end

    create unique_index(:document_recoveries, [:person_id, :target])
    create index(:document_recoveries, [:document_id])
    create index(:document_recoveries, [:resource_hub_id])
    create index(:document_recoveries, [:folder_id])
  end
end
