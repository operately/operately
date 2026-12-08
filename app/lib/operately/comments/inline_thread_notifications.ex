defmodule Operately.Comments.InlineThreadNotifications do
  import Ecto.Query
  alias Operately.{Repo, ResourceHubs}
  alias Operately.Comments.InlineThread
  alias Operately.Repo.Getter.{AccessQuery, Args, BaseQuery}
  alias Operately.Updates.Comment

  def recipients(activity) do
    thread_id = activity.content["inline_thread_id"]

    with {:ok, thread} <- InlineThread.get(:system, id: thread_id),
         true <- Repo.exists?(from c in Comment, where: c.id == ^activity.content["comment_id"] and c.entity_id == ^thread.id and c.entity_type == :inline_thread) do
      ResourceHubs.Notifications.get_document_subscribers(thread.resource_id)
      |> Enum.uniq()
      |> Enum.reject(&(&1 == activity.author_id))
      |> filter_authorized_candidates(thread.id)
    else
      _ -> []
    end
  end

  defp filter_authorized_candidates([], _thread_id), do: []

  defp filter_authorized_candidates(candidate_ids, thread_id) do
    args = Args.parse(id: thread_id)
    {query, profile} = BaseQuery.build(InlineThread, args)

    authorized_ids =
      query
      |> AccessQuery.select_authorized_person_ids(candidate_ids, args.required_access_level, profile.access_contexts)
      |> Repo.all(with_deleted: args.with_deleted)
      |> MapSet.new()

    Enum.filter(candidate_ids, &MapSet.member?(authorized_ids, &1))
  end
end
