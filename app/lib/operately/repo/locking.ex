defmodule Operately.Repo.Locking do
  @moduledoc """
  Row locking helpers for transactional operations.

  `FOR UPDATE` reloads a bare row without preloads. Callers that already have
  associations loaded on the input struct can restore them onto the locked row
  so later Multi steps keep working.
  """

  import Ecto.Query, only: [from: 2]

  alias Operately.Messages.Message
  alias Operately.ResourceHubs.{Document, File, Link, ResourceHub}
  alias Operately.Updates.Comment

  # Polymorphic comment parents have no foreign key to serialize writes with deletion.
  def lock_comment_parent(multi, %Comment{entity_type: :message, entity_id: id}), do: lock_comment_parent(multi, %Message{id: id})
  def lock_comment_parent(multi, %Comment{entity_type: :resource_hub_document, entity_id: id}), do: lock_comment_parent(multi, %Document{id: id})
  def lock_comment_parent(multi, %Comment{entity_type: :resource_hub_file, entity_id: id}), do: lock_comment_parent(multi, %File{id: id})
  def lock_comment_parent(multi, %Comment{entity_type: :resource_hub_link, entity_id: id}), do: lock_comment_parent(multi, %Link{id: id})

  def lock_comment_parent(multi, %schema{} = parent) when schema in [Message, Document, File, Link] do
    Ecto.Multi.run(multi, :current, fn repo, _ -> lock_for_update(repo, parent) end)
  end

  def lock_comment_parent(multi, _), do: multi

  @doc """
  Locks `resource` by primary key inside `repo`.

  Returns `{:ok, locked}` with loaded associations copied from `resource`, or
  `{:error, :not_found}`.
  """
  def lock_for_update(repo, %{__struct__: _, id: id} = resource) when not is_nil(id) do
    query =
      from(r in resource.__struct__,
        where: r.id == ^id,
        lock: "FOR UPDATE"
      )

    case repo.one(query) do
      nil -> {:error, :not_found}
      locked -> {:ok, restore_loaded_associations(locked, resource)}
    end
  end

  @doc "Locks a resource hub against deletion while allowing search workers to read it."
  def lock_resource_hub(repo, hub_id) do
    query = from(h in ResourceHub, where: h.id == ^hub_id, select: h.id, lock: "FOR KEY SHARE")

    case repo.one(query) do
      nil -> {:error, :not_found}
      id -> {:ok, id}
    end
  end

  @doc """
  Copies associations that are already loaded on `source` onto `locked`.
  """
  def restore_loaded_associations(locked, source) do
    source.__struct__.__schema__(:associations)
    |> Enum.reduce(locked, fn association, acc ->
      association_value = Map.fetch!(source, association)

      if Ecto.assoc_loaded?(association_value) do
        Map.put(acc, association, association_value)
      else
        acc
      end
    end)
  end
end
