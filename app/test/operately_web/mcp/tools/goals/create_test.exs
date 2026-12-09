defmodule OperatelyWeb.Mcp.Tools.Goals.CreateTest do
  use Operately.DataCase, async: true
  use Operately.Support.Notifications

  alias Operately.Access.Binding
  alias Operately.Activities.Activity
  alias Operately.Goals.Goal
  alias Operately.Support.Factory
  alias OperatelyWeb.Mcp.Tools.Goals.Create
  alias OperatelyWeb.Mcp.ToolConnHelper
  alias OperatelyWeb.Paths

  test "call/2 creates a goal in a space" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)

    assert {:ok, %{goal: goal}} =
             Create.call(ToolConnHelper.conn(ctx), %{
               "space_id" => Paths.space_id(ctx.space),
               "name" => "MCP Goal",
               "description" => "Initial goal description",
               "start_date" => "2026-07-01",
               "due_date" => "2026-09-30"
             })

    goal = Operately.Repo.get!(Goal, ToolConnHelper.decode_id!(goal.id))

    assert goal.name == "MCP Goal"
    assert goal.group_id == ctx.space.id
    assert goal.timeframe.contextual_start_date.date == ~D[2026-07-01]
    assert goal.timeframe.contextual_end_date.date == ~D[2026-09-30]
    assert ToolConnHelper.rich_text_to_string(goal.description) == "Initial goal description"
  end

  test "call/2 creates a goal with only required params" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)

    assert {:ok, %{goal: goal}} =
             Create.call(ToolConnHelper.conn(ctx), %{
               "space_id" => Paths.space_id(ctx.space),
               "name" => "MCP Goal"
             })

    goal = Operately.Repo.get!(Goal, ToolConnHelper.decode_id!(goal.id))

    assert goal.name == "MCP Goal"
    assert goal.group_id == ctx.space.id
    assert is_nil(goal.description)
    assert is_nil(goal.champion_id)
    assert is_nil(goal.reviewer_id)
    assert is_nil(goal.parent_goal_id)
    assert goal.timeframe.contextual_start_date.date == Date.utc_today()
    assert goal.timeframe.contextual_end_date == nil
  end

  test "notifies only mentioned people with access to the new private goal" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_company_member(:outside_goal)
      |> Factory.add_space(:space, company_permissions: Binding.no_access())
      |> Factory.add_space_member(:inside_goal, :space)

    assert {:ok, %{goal: goal}} =
             Oban.Testing.with_testing_mode(:manual, fn ->
               Create.call(ToolConnHelper.conn(ctx), %{
                 "space_id" => Paths.space_id(ctx.space),
                 "name" => "Private goal",
                 "description" => "Review with @{#{Paths.person_id(ctx.inside_goal)}} and @{#{Paths.person_id(ctx.outside_goal)}}."
               })
             end)

    goal_id = ToolConnHelper.decode_id!(goal.id)
    activity = Repo.one!(from(a in Activity, where: a.action == "goal_created" and a.content["goal_id"] == ^goal_id))

    dispatch_activity_notifications(activity.id)

    assert Enum.map(fetch_notifications(activity.id), & &1.person_id) == [ctx.inside_goal.id]
  end
end
