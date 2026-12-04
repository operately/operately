defmodule Operately.Operations.MessageArchiving do
  import Ecto.Query
  alias Ecto.Multi
  alias Operately.Notifications.SubscriptionList
  alias Operately.Updates.{Comment, Reaction}
  alias Operately.{Activities, Repo}
  alias Operately.Messages.Permissions
  alias Operately.Operations.Discussions.SharedSteps
  alias Operately.Search.IndexUpdates

  def run(author, message) do
    Multi.new()
    |> SharedSteps.lock_message(author, message.id)
    |> Multi.run(:permission, fn _, %{current: current} ->
      with {:ok, :allowed} <- Permissions.check_archive(author, current, company_read_only: false),
           :ok <- can_discard(message, current) do
        {:ok, :allowed}
      end
    end)
    |> Multi.delete_all(:comments, from(c in Comment, where: c.entity_type == :message and c.entity_id == ^message.id, select: c.id))
    |> Multi.delete_all(:reactions, fn %{comments: {_, reply_ids}} ->
      from r in Reaction,
        where: r.entity_type == :message and r.entity_id == ^message.id,
        or_where: r.entity_type == :comment and r.entity_id in ^reply_ids
    end)
    |> Multi.delete(:message, fn %{current: current} -> current end)
    |> Multi.delete_all(:subscription_lists, from(l in SubscriptionList, where: l.parent_type == :message and l.parent_id == ^message.id))
    |> SharedSteps.cancel_job(message.id)
    |> Multi.merge(fn %{current: current} -> record_activity(Multi.new(), author, current) end)
    |> IndexUpdates.delete(:search_discussion, "discussion", message.id)
    |> Repo.transaction()
    |> SharedSteps.result()
  end

  defp can_discard(%{state: state}, %{state: :published}) when state != :published, do: {:error, :forbidden}
  defp can_discard(_, %{state: :published, messages_board_id: nil}), do: {:error, :forbidden}
  defp can_discard(_, _), do: :ok

  defp record_activity(multi, author, %{state: :published} = message) do
    space = Repo.preload(message, :space).space

    Activities.insert_sync(multi, author.id, :message_archiving, fn _ ->
      %{company_id: space.company_id, space_id: space.id, message_id: message.id, title: message.title}
    end)
  end

  defp record_activity(multi, _, _), do: multi
end
