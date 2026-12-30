defmodule OperatelyWeb.Api.Projects.List do
  @moduledoc """
  Lists projects with optional filtering and includes.
  """

  use TurboConnect.Query
  use OperatelyWeb.Api.EndpointHelpers

  import Operately.Access.Filters, only: [filter_by_view_access: 2]

  alias OperatelyWeb.Api.Serializer
  alias Operately.Goals.Goal
  alias Operately.Projects.Project

  inputs do
    field? :only_my_projects, :boolean, null: true
    field? :only_reviewed_by_me, :boolean, null: true

    field? :space_id, :id, null: true
    field? :goal_id, :id, null: true

    field? :include_space, :boolean, null: true
    field? :include_milestones, :boolean, null: true
    field? :include_contributors, :boolean, null: true
    field? :include_last_check_in, :boolean, null: true
    field? :include_champion, :boolean, null: true
    field? :include_reviewer, :boolean, null: true
    field? :include_goal, :boolean, null: true
    field? :include_privacy, :boolean, null: true
    field? :include_retrospective, :boolean, null: true
  end

  outputs do
    field :projects, list_of(:project), null: false
  end

  def call(conn, inputs) do
    projects = load(me(conn), inputs)
    output = %{projects: Serializer.serialize(projects, level: :full)}

    {:ok, output}
  end

  defp load(person, inputs) do
    include_filters = extract_include_filters(inputs)

    (from p in Project, as: :project, preload: [:task_board])
    |> Project.scope_company(person.company_id)
    |> Project.scope_visibility(person.id)
    |> Project.scope_space(inputs[:space_id])
    |> Project.scope_goal(inputs[:goal_id])
    |> filter_by_view_access(person.id)
    |> apply_role_filter(person, inputs)
    |> include_requested(include_filters)
    |> Project.order_by_name()
    |> Repo.all()
    |> load_privacy(inputs[:include_privacy])
    |> authorize_linked_goals(person, inputs)
    |> Enum.map(&sync_milestone_project_goal_ids/1)
    |> Project.after_load_hooks()
  end

  defp apply_role_filter(query, person, inputs) do
    cond do
      inputs[:only_reviewed_by_me] -> Project.scope_role(query, person.id, [:reviewer])
      inputs[:only_my_projects] -> Project.scope_role(query, person.id, [:champion, :contributor])
      true -> query
    end
  end

  def include_requested(query, requested) do
    Enum.reduce(requested, query, fn include, q ->
      case include do
        :include_closed_by -> from p in q, preload: [:closed_by]
        :include_space -> from p in q, preload: [:group]
        :include_contributors -> from p in q, preload: [contributors: :person]
        :include_last_check_in -> from p in q, preload: [last_check_in: :author]
        :include_champion -> from p in q, preload: [:champion]
        :include_reviewer -> from p in q, preload: [:reviewer]
        :include_milestones -> from p in q, preload: [milestones: :project]
        :include_retrospective -> from p in q, preload: [:retrospective]
        :include_privacy -> q
        _ -> q
      end
    end)
  end

  defp load_privacy(projects, true), do: Project.load_privacy(projects)
  defp load_privacy(projects, _), do: projects

  defp authorize_linked_goals(projects, person, inputs) do
    visible_goals = load_visible_goals(projects, person)

    projects
    |> filter_by_visible_goal(inputs[:goal_id], visible_goals)
    |> Enum.map(fn project ->
      case Map.get(visible_goals, project.goal_id) do
        nil -> %{project | goal_id: nil, goal: nil}
        goal -> %{project | goal: if(inputs[:include_goal], do: goal, else: nil)}
      end
    end)
  end

  defp sync_milestone_project_goal_ids(%Project{milestones: milestones} = project) when is_list(milestones) do
    milestones =
      Enum.map(milestones, fn
        %{project: %Project{} = milestone_project} = milestone ->
          %{milestone | project: %{milestone_project | goal_id: project.goal_id}}

        milestone ->
          milestone
      end)

    %{project | milestones: milestones}
  end

  defp sync_milestone_project_goal_ids(project), do: project

  defp load_visible_goals(projects, person) do
    ids = projects |> Enum.map(& &1.goal_id) |> Enum.reject(&is_nil/1) |> Enum.uniq()

    case ids do
      [] -> %{}
      ids -> Goal.list(person, company_id: person.company_id, opts: [ids: ids]) |> Map.new(&{&1.id, &1})
    end
  end

  defp filter_by_visible_goal(projects, nil, _visible_goals), do: projects

  defp filter_by_visible_goal(projects, goal_id, visible_goals) do
    if Map.has_key?(visible_goals, goal_id), do: projects, else: []
  end
end
