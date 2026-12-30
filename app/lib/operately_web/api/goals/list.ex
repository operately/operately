defmodule OperatelyWeb.Api.Goals.List do
  @moduledoc """
  Lists goals with optional filtering by space and includes for related data.
  """

  use TurboConnect.Query
  use OperatelyWeb.Api.EndpointHelpers

  import Operately.Access.Filters, only: [filter_by_view_access: 2]

  alias Operately.Goals.CheckInTargets
  alias OperatelyWeb.Api.Serializer
  alias Operately.Goals.Goal
  alias Operately.Projects.Project
  alias Operately.Groups.Group

  inputs do
    field? :space_id, :id, null: true

    field? :include_projects, :boolean, null: true
    field? :include_space, :boolean, null: true
    field? :include_last_check_in, :boolean, null: true

    field? :include_champion, :boolean, null: true
    field? :include_reviewer, :boolean, null: true
  end

  outputs do
    field? :goals, list_of(:goal), null: true
  end

  def call(conn, inputs) do
    goals = load(me(conn), inputs)
    output = %{goals: Serializer.serialize(goals, level: :full)}

    {:ok, output}
  end

  defp load(person, inputs) do
    include_filters = extract_include_filters(inputs)
    visible_parents = from(g in Goal, as: :goal) |> filter_by_view_access(person.id)

    from(p in Goal, as: :goal, preload: [:checks, parent_goal: ^visible_parents, targets: ^Operately.Goals.targets_with_current_values(person)])
    |> Goal.scope_space(inputs[:space_id])
    |> Goal.scope_company(person.company_id)
    |> include_requested(include_filters, person)
    |> filter_by_view_access(person.id)
    |> Repo.all()
    |> CheckInTargets.load_last_check_in_visibility(person)
  end

  defp include_requested(query, requested, person) do
    Enum.reduce(requested, query, fn include, q ->
      case include do
        :include_projects ->
          projects = from(p in Project, preload: [:champion, :reviewer]) |> filter_by_view_access(person.id)
          from p in q, preload: [projects: ^projects]

        :include_space ->
          spaces = from(s in Group, as: :space) |> filter_by_view_access(person.id)
          from p in q, preload: [group: ^spaces]

        :include_champion ->
          from p in q, preload: [:champion]

        :include_reviewer ->
          from p in q, preload: [:reviewer]

        :include_last_check_in ->
          from p in q, preload: [last_update: [:author, [reactions: :person]]]

        _ ->
          q
      end
    end)
  end
end
