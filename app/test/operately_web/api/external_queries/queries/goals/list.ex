defmodule OperatelyWeb.Api.ExternalQueries.Queries.Goals.List do
  use Operately.Support.ExternalApi.QuerySpec

  alias Operately.Support.Factory
  alias Operately.Access.Binding
  alias OperatelyWeb.Paths

  def query_name, do: "goals/list"

  @impl true
  def setup(ctx) do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_company_member(:requester)
      |> Factory.add_space(:space)
      |> Factory.add_goal(:goal, :space)
      |> Factory.add_project(:visible_project, :space, goal: :goal, company_access_level: Binding.view_access())
      |> Factory.add_project(:private_project, :space,
        goal: :goal,
        company_access_level: Binding.no_access(),
        space_access_level: Binding.no_access()
      )

    # The external auth driver issues its token to :creator.
    Map.put(ctx, :creator, ctx.requester)
  end

  @impl true
  def inputs(ctx) do
    %{space_id: Paths.space_id(ctx.space), include_projects: true}
  end

  @impl true
  def assert(response, ctx) do
    assert is_list(response.goals)
    assert [goal] = Enum.filter(response.goals, &(&1.id == Paths.goal_id(ctx.goal)))
    assert Enum.map(goal.projects, & &1.id) == [Paths.project_id(ctx.visible_project)]
  end
end
