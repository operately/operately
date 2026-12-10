defmodule Operately.Notifications.ReactionTarget do
  alias Operately.{Comments, Projects, Repo, Updates}
  alias Operately.Activities.Activity
  alias Operately.Comments.{CommentThread, MilestoneComment}
  alias Operately.Goals.{Goal, Update}
  alias Operately.Kpis.KpiEntry
  alias Operately.Groups.Group
  alias Operately.Messages.Message
  alias Operately.Projects.{CheckIn, Milestone, Project, Retrospective}
  alias Operately.ResourceHubs.{Document, File, Link, Parent, ResourceHub}
  alias Operately.Tasks.Task
  alias Operately.Updates.Comment
  alias OperatelyWeb.Paths

  @schemas [
    message: Message,
    comment: Comment,
    goal_update: Update,
    project_check_in: CheckIn,
    comment_thread: CommentThread,
    project_retrospective: Retrospective,
    resource_hub_document: Document,
    resource_hub_file: File,
    resource_hub_link: Link
  ]

  def types, do: Keyword.keys(@schemas)
  def schema(type), do: Keyword.get(@schemas, type)

  def type(%module{}) do
    Enum.find_value(@schemas, fn {type, schema} -> if schema == module, do: type end)
  end

  def author_id(%CommentThread{author_id: nil, parent_type: :activity, parent_id: parent_id}) do
    case Repo.get(Activity, parent_id) do
      %Activity{author_id: author_id} -> author_id
      nil -> nil
    end
  end

  def author_id(%{author_id: author_id}), do: author_id

  def accessible?(person, type, id), do: match?({:ok, _}, fetch(person, type, id))

  def destination(person, %{target_id: id, target_type: type}) do
    with {:ok, target} <- fetch(person, type, id) do
      company = Repo.preload(person, :company).company
      destination_for(person, company, target)
    end
  end

  defp fetch(person, type, id) when type in [:message, :comment_thread], do: Comments.get_parent(person, id, type)
  defp fetch(person, :project_check_in, id), do: Projects.get_check_in_with_access_level(id, person.id)
  defp fetch(person, :goal_update, id), do: Update.get(person, id: id)
  defp fetch(person, :project_retrospective, id), do: Retrospective.get(person, id: id)

  defp fetch(person, type, id) when type in [:resource_hub_document, :resource_hub_file, :resource_hub_link] do
    module = schema(type)
    module.get(person, id: id)
  end

  defp fetch(person, :comment, id) do
    with %Comment{entity_type: type} <- Repo.get(Comment, id),
         {:ok, parent_type} <- comment_parent_type(type) do
      Updates.get_comment_with_access_level(id, person.id, parent_type)
    else
      _ -> {:error, :not_found}
    end
  end

  defp comment_parent_type(:project_milestone), do: {:ok, :milestone}

  defp comment_parent_type(type) do
    if type in Comment.parent_types(), do: {:ok, type}, else: {:error, :not_found}
  end

  defp destination_for(_person, company, %Message{} = message), do: discussion_destination(company, message)

  defp destination_for(_person, company, %CheckIn{} = check_in), do: project_check_in_destination(company, check_in)
  defp destination_for(_person, company, %Retrospective{} = retrospective), do: retrospective_destination(company, retrospective)
  defp destination_for(_person, company, %Update{} = update), do: goal_update_destination(company, update)
  defp destination_for(_person, company, %CommentThread{activity: activity}), do: activity_destination(company, activity)

  defp destination_for(_person, company, %schema{} = resource) when schema in [Document, File, Link] do
    resource_destination(company, resource)
  end

  defp destination_for(person, company, %Comment{entity_type: type, entity_id: parent_id} = comment) do
    case type do
      :message ->
        with %Message{} = message <- Repo.get(Message, parent_id), do: discussion_destination(company, message, comment)

      :comment_thread ->
        with {:ok, %{activity: activity}} <- Comments.get_parent(person, parent_id, :comment_thread) do
          activity_destination(company, activity, comment)
        end

      :project_milestone ->
        with %MilestoneComment{milestone: %Milestone{} = milestone} <- Repo.get_by(MilestoneComment, comment_id: comment.id) |> Repo.preload(milestone: :project),
             do: destination(milestone.project, milestone.title, Paths.project_milestone_path(company, milestone, comment))

      :project_check_in ->
        with %CheckIn{} = check_in <- Repo.get(CheckIn, parent_id),
             do: project_check_in_destination(company, check_in, comment)

      :project_retrospective ->
        with %Retrospective{} = retrospective <- Repo.get(Retrospective, parent_id),
             do: retrospective_destination(company, retrospective, comment)

      :goal_update ->
        with %Update{} = update <- Repo.get(Update, parent_id),
             do: goal_update_destination(company, update, comment)

      :kpi_entry ->
        with %KpiEntry{kpi: kpi} <- Repo.get(KpiEntry, parent_id) |> Repo.preload(kpi: :space),
             do: destination(kpi.space, kpi.name, Paths.space_kpi_path(company, kpi.space, kpi, comment))

      type when type in [:project_task, :space_task] ->
        with %Task{} = task <- Repo.get(Task, parent_id) |> Repo.preload([:space, :project]) do
          case task do
            %Task{project: %Project{} = project} ->
              destination(project, task.name, Paths.project_task_path(company, task, comment))

            %Task{space: %Group{} = space} ->
              path = Paths.space_task_path(company, space, task) <> "#" <> Paths.comment_id(comment)
              destination(space, task.name, path)

            _ ->
              {:error, :not_found}
          end
        end

      type when type in [:resource_hub_document, :resource_hub_file, :resource_hub_link] ->
        with %{} = resource <- Repo.get(schema(type), parent_id),
             do: resource_destination(company, resource, comment)
    end
  end

  defp discussion_destination(company, message, comment \\ nil) do
    message = Repo.preload(message, [:goal, :project, :space])

    {parent, path} =
      cond do
        message.goal_id -> {message.goal, Paths.goal_discussion_path(company, message)}
        message.project_id -> {message.project, Paths.project_discussion_path(company, message)}
        true -> {message.space, Paths.message_path(company, message)}
      end

    destination(parent, message.title, comment_path(path, comment))
  end

  defp project_check_in_destination(company, check_in, comment \\ nil) do
    project = Repo.preload(check_in, :project).project
    destination(project, name(project), comment_path(Paths.project_check_in_path(company, check_in), comment))
  end

  defp retrospective_destination(company, retrospective, comment \\ nil) do
    with %{project: %Project{} = project} <- Repo.preload(retrospective, :project) do
      destination(project, project.name, comment_path(Paths.project_retrospective_path(company, project), comment))
    end
  end

  defp goal_update_destination(company, update, comment \\ nil) do
    goal = Repo.preload(update, :goal).goal
    destination(goal, name(goal), comment_path(Paths.goal_check_in_path(company, update), comment))
  end

  defp resource_destination(company, resource, comment \\ nil) do
    with %{resource_hub: %ResourceHub{} = hub} = resource <- Parent.preload_child_resource_hub(resource) do
      path =
        case resource do
          %Document{} -> Paths.document_path(company, resource)
          %File{} -> Paths.file_path(company, resource)
          %Link{} -> Paths.link_path(company, resource)
        end

      {:ok, %{parent: Parent.notification_parent(hub), name: resource.name, path: comment_path(path, comment)}}
    end
  end

  defp activity_destination(company, %Activity{content: content} = activity, comment \\ nil) do
    cond do
      id = content["discussion_id"] ->
        with %Message{} = message <- Repo.get(Message, id), do: discussion_destination(company, message, comment)

      id = content["goal_id"] ->
        with %Goal{} = goal <- Repo.get(Goal, id),
             do: destination(goal, name(goal), comment_path(Paths.goal_activity_path(company, activity), comment))

      id = content["project_id"] ->
        with %Project{} = project <- Repo.get(Project, id),
             do: destination(project, name(project), comment_path(Paths.project_activity_path(company, activity), comment))

      true ->
        {:error, :not_found}
    end
  end

  defp destination(%schema{} = parent, name, path) when schema in [Group, Project, Goal] do
    {:ok, %{parent: %{type: Parent.parent_type(parent), id: parent.id, name: parent.name}, name: name, path: path}}
  end

  defp destination(_parent, _name, _path), do: {:error, :not_found}

  defp comment_path(path, nil), do: path
  defp comment_path(path, comment), do: path <> "#" <> Paths.comment_id(comment)

  defp name(%{name: name}), do: name
  defp name(_parent), do: nil
end
