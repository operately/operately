defmodule Operately.ResourceHubs.DocumentRecovery do
  @moduledoc "A person's private edits to an existing document or a new document in a hub root or folder."
  use Operately.Schema
  import Ecto.Query, only: [from: 2]

  alias Operately.ResourceHubs.{Document, Folder, ResourceHub}

  @parent_fields [:document_id, :resource_hub_id, :folder_id]
  @max_snapshot_bytes 4 * 1024 * 1024

  schema "document_recoveries" do
    belongs_to :person, Operately.People.Person
    belongs_to :document, Document
    belongs_to :resource_hub, ResourceHub
    belongs_to :folder, Folder

    field :revision, :string
    field :snapshot, :string, redact: true

    timestamps()
  end

  def changeset(attrs) do
    %__MODULE__{}
    |> cast(attrs, [:person_id, :revision, :snapshot | @parent_fields], empty_values: [])
    |> validate_required([:person_id, :revision, :snapshot])
    |> validate_parent()
    |> validate_length(:snapshot, max: @max_snapshot_bytes, count: :bytes)
    |> foreign_key_constraint(:person_id)
    |> foreign_key_constraint(:document_id)
    |> foreign_key_constraint(:resource_hub_id)
    |> foreign_key_constraint(:folder_id)
  end

  def for_person(person, %Document{} = document) do
    from r in __MODULE__, where: r.person_id == ^person.id and r.document_id == ^document.id
  end

  def for_person(person, %Folder{} = folder) do
    from r in __MODULE__, where: r.person_id == ^person.id and r.folder_id == ^folder.id
  end

  def for_person(person, %ResourceHub{} = hub) do
    from r in __MODULE__, where: r.person_id == ^person.id and r.resource_hub_id == ^hub.id
  end

  defp validate_parent(changeset) do
    if Enum.count(@parent_fields, &(!is_nil(get_field(changeset, &1)))) == 1 do
      changeset
    else
      add_error(changeset, :document_id, "exactly one of document_id, resource_hub_id, or folder_id must be present")
    end
  end
end
