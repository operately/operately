defmodule Operately.Activities.Notifications.ReactionReceived do
  import Ecto.Query, only: [from: 2]

  alias Ecto.Multi
  alias Operately.Activities
  alias Operately.Activities.Activity
  alias Operately.Notifications.{Notification, ReactionTarget}
  alias Operately.Operations.NotificationsBulkCreate
  alias Operately.People.Person
  alias Operately.Updates.Reaction

  # The reaction operation holds the target lock for this entire write.
  def record(repo, target, reaction) do
    with recipient_id when is_binary(recipient_id) and recipient_id != reaction.person_id <- ReactionTarget.author_id(target),
         %Person{} = recipient <- repo.get(Person, recipient_id),
         true <- Person.active?(recipient),
         false <- already_reacted?(repo, reaction),
         notifications = for_target(recipient_id, reaction),
         false <- already_notified?(repo, notifications, reaction.person_id),
         true <- ReactionTarget.accessible?(recipient, reaction.entity_type, reaction.entity_id) do
      case find_unread_activity(repo, notifications) do
        nil -> create_notification(repo, recipient, reaction)
        {notification, activity} -> add_reactor(repo, notification, activity, reaction.person_id)
      end
    else
      _ -> {:ok, []}
    end
  end

  defp already_reacted?(repo, reaction) do
    from(r in Reaction,
      where: r.entity_id == ^reaction.entity_id and r.entity_type == ^reaction.entity_type,
      where: r.person_id == ^reaction.person_id and r.id != ^reaction.id
    )
    |> repo.exists?()
  end

  defp for_target(recipient_id, reaction) do
    target_type = Atom.to_string(reaction.entity_type)

    from(n in Notification,
      join: a in assoc(n, :activity),
      where: n.person_id == ^recipient_id and a.action == "reaction_received",
      where: a.content["target_id"] == ^reaction.entity_id and a.content["target_type"] == ^target_type
    )
  end

  defp already_notified?(repo, notifications, reactor_id) do
    from([_n, a] in notifications, where: fragment("jsonb_exists(?, ?)", a.content["reactor_ids"], ^reactor_id))
    |> repo.exists?()
  end

  defp find_unread_activity(repo, notifications) do
    from([n, a] in notifications, where: not n.read, select: {n, a}, lock: fragment("FOR UPDATE OF ?", n))
    |> repo.one()
  end

  defp create_notification(repo, recipient, reaction) do
    Multi.new()
    |> Activities.insert_sync(
      reaction.person_id,
      :reaction_received,
      fn _ ->
        %{company_id: recipient.company_id, target_id: reaction.entity_id, target_type: reaction.entity_type, reactor_ids: [reaction.person_id]}
      end,
      include_notification: false
    )
    |> Multi.run(:notifications, fn repo, %{activity: activity} ->
      NotificationsBulkCreate.insert(repo, [%{person_id: recipient.id, activity_id: activity.id, should_send_email: true}])
    end)
    |> repo.transaction()
    |> case do
      {:ok, %{notifications: notifications}} -> {:ok, notifications}
      {:error, _step, reason, _changes} -> {:error, reason}
    end
  end

  defp add_reactor(repo, notification, activity, reactor_id) do
    content = Map.update!(activity.content, "reactor_ids", &(&1 ++ [reactor_id]))

    with {:ok, _} <- repo.update(Activity.changeset(activity, %{content: content})) do
      {:ok, [notification]}
    end
  end
end
