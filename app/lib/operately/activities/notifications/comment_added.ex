defmodule Operately.Activities.Notifications.CommentAdded do
  alias Operately.{Goals, Projects, Repo}
  alias Operately.Updates.Comment

  def dispatch(activity) do
    get_subscribers(activity)
    |> Enum.map(fn person_id ->
      %{
        person_id: person_id,
        activity_id: activity.id,
        should_send_email: true
      }
    end)
    |> Operately.Notifications.bulk_create()
  end

  defp get_subscribers(%{content: content, author_id: author_id}) do
    case Repo.get_by(Comment, id: content["comment_id"], entity_type: :comment_thread) do
      %Comment{entity_id: thread_id} ->
        thread_subscribers(content, thread_id, author_id)

      nil ->
        []
    end
  end

  defp thread_subscribers(%{"goal_id" => goal_id}, thread_id, author_id) when is_binary(goal_id) do
    Goals.Notifications.get_goal_thread_subscribers(nil, goal_id, comment_thread_id: thread_id, ignore: [author_id])
  end

  defp thread_subscribers(%{"project_id" => project_id}, thread_id, author_id) when is_binary(project_id) do
    Projects.Notifications.get_discussion_subscribers(thread_id, ignore: [author_id])
  end
end
