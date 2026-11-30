defmodule OperatelyWeb.Api.Wrappers.Notifications.ResourceSubscription do
  @resource_modules [
    project_check_in: Operately.Projects.CheckIn,
    project_retrospective: Operately.Projects.Retrospective,
    goal_update: Operately.Goals.Update,
    message: Operately.Messages.Message,
    resource_hub_document: Operately.ResourceHubs.Document,
    resource_hub_file: Operately.ResourceHubs.File,
    resource_hub_link: Operately.ResourceHubs.Link,
    comment_thread: Operately.Comments.CommentThread,
    project: Operately.Projects.Project,
    milestone: Operately.Projects.Milestone,
    project_task: Operately.Tasks.Task,
    space_task: Operately.Tasks.Task,
    kpi: Operately.Kpis.Kpi
  ]

  def resource_types, do: Keyword.keys(@resource_modules)

  def resolve(me, %{resource_id: id, resource_type: type}) do
    with {:ok, resource} <- load_resource(me, id, type),
         %{id: list_id, parent_type: parent_type} <- resource.subscription_list,
         true <- parent_type == subscription_parent_type(type, resource) do
      {:ok, list_id}
    else
      {:error, _} = error -> error
      _ -> {:error, :not_found}
    end
  end

  defp load_resource(me, id, type) when type in [:message, :comment_thread] do
    Operately.Notifications.get_subscription_resource(me, type, id: id, opts: [preload: :subscription_list])
  end

  defp load_resource(me, id, type) do
    case Keyword.fetch(@resource_modules, type) do
      {:ok, module} -> module.get(me, id: id, opts: [preload: :subscription_list])
      :error -> {:error, :bad_request}
    end
  end

  defp subscription_parent_type(:milestone, _resource), do: :project_milestone
  defp subscription_parent_type(:comment_thread, %Operately.Messages.Message{}), do: :message
  defp subscription_parent_type(type, _resource), do: type
end
