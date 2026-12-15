defmodule Operately.Repo.Migrations.AddBlobAttachments do
  use Ecto.Migration

  def change do
    alter table(:blobs) do
      add :attachment_state, :string, null: false, default: "legacy"
    end

    create constraint(:blobs, :valid_attachment_state,
             check: "attachment_state IN ('legacy', 'fresh', 'claimed')"
           )

    create table(:blob_attachments, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :blob_id, references(:blobs, type: :binary_id, on_delete: :delete_all), null: false
      add :resource_type, :string, null: false
      add :resource_id, :binary_id, null: false

      timestamps()
    end

    create unique_index(:blob_attachments, [:blob_id, :resource_type, :resource_id])
    create index(:blob_attachments, [:resource_type, :resource_id])
  end
end
