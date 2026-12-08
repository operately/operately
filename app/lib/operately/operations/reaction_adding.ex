defmodule Operately.Operations.ReactionAdding do
  alias Operately.Updates.Reaction
  alias Operately.Repo

  def run(creator, entity_id, entity_type, emoji) do
    changeset = Reaction.changeset(%{
      person_id: creator.id, 
      entity_id: entity_id, 
      entity_type: entity_type, 
      emoji: emoji
    })

    case Ecto.Changeset.get_field(changeset, :entity_type) do
      :resource_hub_document -> insert_with_parent(changeset, %Operately.ResourceHubs.Document{id: entity_id})
      :resource_hub_file -> insert_with_parent(changeset, %Operately.ResourceHubs.File{id: entity_id})
      :resource_hub_link -> insert_with_parent(changeset, %Operately.ResourceHubs.Link{id: entity_id})
      :message -> insert_with_parent(changeset, %Operately.Messages.Message{id: entity_id})
      :comment -> insert_with_parent(changeset, %Operately.Updates.Comment{id: entity_id})
      _ -> Repo.insert(changeset)
    end
  end

  defp insert_with_parent(changeset, parent) do
    Repo.transact(fn ->
      with {:ok, _} <- Operately.Repo.Locking.lock_for_update(Repo, parent), do: Repo.insert(changeset)
    end)
  end
end
