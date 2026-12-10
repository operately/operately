defmodule Operately.Operations.ReactionAdding do
  alias Operately.Activities.Notifications.ReactionReceived
  alias Operately.Notifications.ReactionTarget
  alias Operately.Operations.NotificationsBulkCreate
  alias Operately.Repo
  alias Operately.Updates.Reaction

  def run(creator, entity_id, entity_type, emoji) do
    changeset =
      Reaction.changeset(%{
        person_id: creator.id,
        entity_id: entity_id,
        entity_type: entity_type,
        emoji: emoji
      })

    type = Ecto.Changeset.get_field(changeset, :entity_type)

    case ReactionTarget.schema(type) do
      nil -> Repo.insert(changeset)
      schema -> insert_with_parent(changeset, struct!(schema, id: entity_id))
    end
  end

  defp insert_with_parent(changeset, target) do
    result =
      Repo.transact(fn ->
        with {:ok, target} <- Operately.Repo.Locking.lock_for_update(Repo, target),
             {:ok, reaction} <- Repo.insert(changeset),
             {:ok, notifications} <- ReactionReceived.record(Repo, target, reaction) do
          {:ok, {reaction, notifications}}
        end
      end)

    case result do
      {:ok, {reaction, notifications}} ->
        NotificationsBulkCreate.broadcast_unread_counts(notifications)
        {:ok, reaction}

      error ->
        error
    end
  end
end
