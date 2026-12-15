defmodule Operately.Operations.GoalClosing do
  alias Ecto.Multi
  alias Operately.Repo
  alias Operately.Goals
  alias Operately.Activities
  alias Operately.Comments.CommentThread
  alias Operately.Operations.Notifications.{Subscription, SubscriptionList}
  alias Operately.Search.IndexUpdates
  alias Operately.Search.CoreWorkIndexUpdates

  def run(author, goal, attrs) do
    Multi.new()
    |> Multi.run(:locked_goal, fn repo, _ -> Repo.Locking.lock_for_update(repo, goal) end)
    |> Multi.merge(fn %{locked_goal: locked} -> close(author, locked, attrs) end)
    |> Repo.transaction()
    |> Repo.extract_result(:goal)
  end

  defp close(author, goal, attrs) do
    changeset = Goals.Goal.changeset(goal, %{
      closed_at: goal.closed_at || DateTime.utc_now(),
      closed_by_id: goal.closed_by_id || author.id,
      success: attrs.success,
      success_status: attrs.success_status
    })

    Multi.new()
    |> SubscriptionList.insert(attrs)
    |> Subscription.insert(author, attrs)
    |> Multi.update(:goal, changeset)
    |> capture_readings_on_close(goal)
    |> Activities.insert_sync(author.id, :goal_closing, fn _changes ->
      %{
        company_id: author.company_id,
        space_id: goal.group_id,
        goal_id: goal.id,
        success: attrs.success,
        success_status: attrs.success_status,
      }
    end, include_notification: false)
    |> Multi.insert(:thread, fn changes ->
      CommentThread.changeset(%{
        parent_id: changes.activity.id,
        parent_type: "activity",
        message: attrs.content,
        subscription_list_id: changes.subscription_list.id
      })
      |> Operately.Blobs.Attachments.track(author)
    end)
    |> Multi.update(:activity_with_thread, fn changes ->
      Activities.Activity.changeset(changes.activity, %{
        comment_thread_id: changes.thread.id
      })
    end)
    |> SubscriptionList.update(:thread)
    |> Activities.dispatch_notification()
    |> IndexUpdates.enqueue(:search_goal, "goal", goal.id)
    |> CoreWorkIndexUpdates.enqueue_goal(goal.id)
  end

  defp capture_readings_on_close(multi, %{closed_at: nil} = goal) do
    Multi.update_all(multi, :closing_readings, Goals.capture_closing_readings_query(goal.id), [])
  end

  defp capture_readings_on_close(multi, _closed_goal), do: multi
end
