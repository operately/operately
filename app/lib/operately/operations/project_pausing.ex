defmodule Operately.Operations.ProjectPausing do
  alias Ecto.Multi
  alias Operately.Repo
  alias Operately.Projects
  alias Operately.Activities
  alias Operately.Comments.CommentThread
  alias Operately.Operations.Notifications.{Subscription, SubscriptionList}
  alias Operately.Search.IndexUpdates
  alias Operately.Search.CoreWorkIndexUpdates

  def run(author, project, attrs) do
    changeset = Projects.Project.changeset(project, %{status: "paused"})

    Multi.new()
    |> SubscriptionList.insert(attrs)
    |> Subscription.insert(author, attrs)
    |> Multi.update(:project, changeset)
    |> Activities.insert_sync(author.id, :project_pausing, fn _changes ->
      %{
        company_id: project.company_id,
        space_id: project.group_id,
        project_id: project.id,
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
    |> IndexUpdates.enqueue(:search_project, "project", project.id)
    |> CoreWorkIndexUpdates.enqueue_project(project.id)
    |> Repo.transaction()
    |> OperatelyWeb.Api.Subscriptions.ProjectUpdated.broadcast_result(project.id)
    |> Repo.extract_result(:project)
  end
end
