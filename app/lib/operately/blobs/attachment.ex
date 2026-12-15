defmodule Operately.Blobs.Attachment do
  use Operately.Schema

  schema "blob_attachments" do
    belongs_to :blob, Operately.Blobs.Blob
    field :resource_type, :string
    field :resource_id, :binary_id

    timestamps()
  end

  def changeset(attrs) do
    %__MODULE__{}
    |> cast(attrs, [:blob_id, :resource_type, :resource_id])
    |> validate_required([:blob_id, :resource_type, :resource_id])
    |> assoc_constraint(:blob)
    |> unique_constraint([:blob_id, :resource_type, :resource_id])
  end
end
