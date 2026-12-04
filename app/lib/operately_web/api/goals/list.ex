defmodule OperatelyWeb.Api.Goals.List do
  @moduledoc """
  Lists goals with optional filtering by space and includes for related data.
  """

  use TurboConnect.Query
  use OperatelyWeb.Api.Helpers

  alias Operately.Goals.CheckInTargets
  alias OperatelyWeb.Api.Serializer
  alias Operately.Goals.Goal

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
    matchers = [company_id: person.company_id]
    matchers = if inputs[:space_id], do: Keyword.put(matchers, :group_id, inputs.space_id), else: matchers

    opts = [
      preload: preload(inputs, person),
      auth_preload: Inputs.parse_includes(inputs, include_projects: [projects: [:champion, :reviewer]])
    ]

    Goal.list(person, matchers ++ [opts: opts])
    |> CheckInTargets.load_last_check_in_visibility(person)
  end

  defp preload(inputs, person) do
    Inputs.parse_includes(inputs,
      include_space: :group,
      include_champion: :champion,
      include_reviewer: :reviewer,
      include_last_check_in: [last_update: [:author, [reactions: :person]]],
      always_include: :parent_goal,
      always_include: :checks,
      always_include: [targets: Operately.Goals.targets_with_current_values(person)]
    )
  end
end
