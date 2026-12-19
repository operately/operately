defmodule Operately.ResourceHubs.DocumentRecovery do
  @moduledoc """
  Private editor state, independent of drafts, document versions and subscriptions.
  Each write compares the last acknowledged revision so a stale tab cannot replace
  or remove another tab's work.
  """
  use Operately.Schema
  import Ecto.Query, only: [from: 2]

  alias Operately.ResourceHubs
  alias Operately.ResourceHubs.{Document, Permissions, ResourceHub}

  schema "document_recoveries" do
    belongs_to :person, Operately.People.Person
    belongs_to :document, Document
    belongs_to :resource_hub, ResourceHub
    belongs_to :folder, ResourceHubs.Folder
    field :target, :string
    field :revision, :string
    field :snapshot, :string, redact: true
    timestamps()
  end

  def authorize(person, inputs, read_only) do
    case {inputs[:document_id], inputs[:resource_hub_id], inputs[:folder_id]} do
      {id, nil, nil} when is_binary(id) ->
        with {:ok, document} <- Document.get(person, id: id),
             {:ok, :allowed} <- Permissions.check(document.request_info.access_level, :can_edit_document, company_read_only: read_only) do
          {:ok, %{person_id: person.id, document_id: id, target: "document:#{id}"}}
        end

      {nil, id, folder_id} when is_binary(id) ->
        with {:ok, hub} <- ResourceHub.get(person, id: id),
             {:ok, :allowed} <- Permissions.check(hub.request_info.access_level, :can_create_document, company_read_only: read_only),
             {:ok, _} <- ResourceHubs.validate_parent_folder(person, id, folder_id) do
          {:ok, %{person_id: person.id, resource_hub_id: id, folder_id: folder_id, target: "new:#{id}:#{folder_id}"}}
        end

      _ ->
        {:error, :bad_request}
    end
  end

  def read(scope) do
    case Repo.get_by(__MODULE__, person_id: scope.person_id, target: scope.target) do
      nil -> %{revision: nil, snapshot: nil}
      copy -> %{revision: copy.revision, snapshot: copy.snapshot}
    end
  end

  def save(_scope, nil, nil), do: {:error, :bad_request}
  def save(_scope, _revision, snapshot) when byte_size(snapshot) > 4_194_304, do: {:error, :bad_request}

  def save(scope, revision, snapshot) do
    next = if snapshot, do: Ecto.UUID.generate()
    now = NaiveDateTime.utc_now(:second)
    changes = [revision: next, snapshot: snapshot, updated_at: now]

    result =
      cond do
        is_nil(revision) ->
          attrs = scope |> Map.merge(Map.new(changes)) |> Map.put(:inserted_at, now)
          Repo.insert_all(__MODULE__, [attrs], on_conflict: :nothing)

        is_nil(snapshot) ->
          Repo.delete_all(matching(scope, revision))

        true ->
          Repo.update_all(matching(scope, revision), set: changes)
      end

    case result do
      {1, _} -> {:ok, %{revision: next}}
      {0, _} -> {:error, :bad_request}
    end
  end

  defp matching(scope, revision) do
    from r in __MODULE__, where: r.person_id == ^scope.person_id and r.target == ^scope.target and r.revision == ^revision
  end
end
