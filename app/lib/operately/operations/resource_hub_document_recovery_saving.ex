defmodule Operately.Operations.ResourceHubDocumentRecoverySaving do
  @moduledoc """
  Saves a private recovery copy. The first save returns a revision that the
  editor must supply to replace or discard that copy.
  """
  import Ecto.Query, only: [from: 2]

  alias Operately.People.Person
  alias Operately.Repo
  alias Operately.ResourceHubs.{Document, DocumentRecovery, Folder, ResourceHub}

  def run(_person, _resource, nil, nil), do: {:error, :stale_revision}
  def run(person, resource, nil, snapshot), do: create(person, resource, snapshot)
  def run(person, resource, revision, nil), do: discard(person, resource, revision)
  def run(person, resource, revision, snapshot), do: update(person, resource, revision, snapshot)

  defp create(person, resource, snapshot) do
    changeset = recovery_changeset(person, resource, snapshot)

    Repo.transact(fn ->
      # On the first save there is no copy to lock. Lock the person so two tabs
      # cannot both pass the existence check before either inserts its copy.
      lock_person(person.id)

      if Repo.exists?(DocumentRecovery.for_person(person, resource)) do
        {:error, :stale_revision}
      else
        with {:ok, copy} <- Repo.insert(changeset) do
          {:ok, copy.revision}
        end
      end
    end)
  end

  defp update(person, resource, expected_revision, snapshot) do
    changeset = recovery_changeset(person, resource, snapshot)

    with {:ok, copy} <- Ecto.Changeset.apply_action(changeset, :update) do
      changes = [revision: copy.revision, snapshot: copy.snapshot, updated_at: NaiveDateTime.utc_now(:second)]

      case Repo.update_all(at_revision(person, resource, expected_revision), set: changes) do
        {1, _} -> {:ok, copy.revision}
        {0, _} -> {:error, :stale_revision}
      end
    end
  end

  defp discard(person, resource, expected_revision) do
    case Repo.delete_all(at_revision(person, resource, expected_revision)) do
      {1, _} -> {:ok, nil}
      {0, _} -> {:error, :stale_revision}
    end
  end

  defp recovery_changeset(person, resource, snapshot) do
    resource
    |> parent_attrs()
    |> Map.put(:person_id, person.id)
    |> Map.put(:snapshot, snapshot)
    |> Map.put(:revision, Ecto.UUID.generate())
    |> DocumentRecovery.changeset()
  end

  defp parent_attrs(%Document{id: id}), do: %{document_id: id}
  defp parent_attrs(%Folder{id: id}), do: %{folder_id: id}
  defp parent_attrs(%ResourceHub{id: id}), do: %{resource_hub_id: id}

  defp lock_person(person_id) do
    Repo.one(from p in Person, where: p.id == ^person_id, select: p.id, lock: "FOR NO KEY UPDATE")
  end

  # Check the revision in the write itself so another tab cannot change it between a read and a write.
  defp at_revision(person, resource, expected_revision) do
    from copy in DocumentRecovery.for_person(person, resource), where: copy.revision == ^expected_revision
  end
end
