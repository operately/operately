defmodule Operately.Operations.GoalReopening do
  alias Ecto.Multi
  alias Operately.Repo
  alias Operately.Activities
  alias Operately.Goals
  alias Operately.Comments.CommentThread
  alias Operately.Operations.Notifications.{Subscription, SubscriptionList}
  alias Operately.Search.IndexUpdates
  alias Operately.Search.CoreWorkIndexUpdates

  @action :goal_reopening

  def run(author, goal, attrs) do
    Multi.new()
    |> Multi.run(:locked_goal, fn repo, _ -> Repo.Locking.lock_for_update(repo, goal) end)
    |> SubscriptionList.insert(attrs)
    |> Subscription.insert(author, attrs)
    |> Multi.update(:goal, fn %{locked_goal: current} ->
      Goals.Goal.changeset(current, %{closed_at: nil, closed_by_id: nil, success: nil, success_status: nil})
    end)
    |> Multi.update_all(:clear_closing_readings, Goals.measured_targets_for_closure(goal.id), set: [closing_value: nil, closing_period: nil])
    |> Activities.insert_sync(author.id, @action, fn _changes ->
      %{
        company_id: author.company_id,
        space_id: goal.group_id,
        goal_id: goal.id,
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
    |> Repo.transaction()
    |> Repo.extract_result(:goal)
  end
end
