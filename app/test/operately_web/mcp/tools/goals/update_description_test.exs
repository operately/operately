defmodule OperatelyWeb.Mcp.Tools.Goals.UpdateDescriptionTest do
  use Operately.DataCase, async: true
  use Operately.Support.Notifications

  alias Operately.Access.Binding
  alias Operately.Activities.Activity
  alias Operately.Support.Factory
  alias OperatelyWeb.Mcp.Tools.Goals.UpdateDescription
  alias OperatelyWeb.Mcp.ToolConnHelper
  alias OperatelyWeb.Paths

  test "call/2 updates a goal description" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_goal(:goal, :space)

    assert {:ok, %{success: true}} =
             UpdateDescription.call(ToolConnHelper.conn(ctx), %{
               "goal_id" => Paths.goal_id(ctx.goal),
               "description" => "Updated goal description"
             })

    assert ToolConnHelper.reload(ctx.goal) |> Map.get(:description) |> ToolConnHelper.rich_text_to_string() == "Updated goal description"
  end

  test "call/2 clears the goal description when description is empty" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_goal(:goal, :space)

    assert {:ok, %{success: true}} =
             UpdateDescription.call(ToolConnHelper.conn(ctx), %{
               "goal_id" => Paths.goal_id(ctx.goal),
               "description" => "Initial goal description"
             })

    assert {:ok, %{success: true}} =
             UpdateDescription.call(ToolConnHelper.conn(ctx), %{
               "goal_id" => Paths.goal_id(ctx.goal),
               "description" => ""
             })

    assert ToolConnHelper.reload(ctx.goal).description == Operately.RichContent.Builder.empty_content()
  end

  test "notifies only mentioned people with access to a private goal" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_company_member(:outside_goal)
      |> Factory.add_space(:space)
      |> Factory.add_space_member(:inside_goal, :space)
      |> Factory.add_goal(:goal, :space, company_access: Binding.no_access())

    assert {:ok, %{success: true}} =
             Oban.Testing.with_testing_mode(:manual, fn ->
               UpdateDescription.call(ToolConnHelper.conn(ctx), %{
                 "goal_id" => Paths.goal_id(ctx.goal),
                 "description" => "Review with @{#{Paths.person_id(ctx.inside_goal)}} and @{#{Paths.person_id(ctx.outside_goal)}}."
               })
             end)

    activity = Repo.one!(from(a in Activity, where: a.action == "goal_description_changed" and a.content["goal_id"] == ^ctx.goal.id))

    dispatch_activity_notifications(activity.id)

    assert Enum.map(fetch_notifications(activity.id), & &1.person_id) == [ctx.inside_goal.id]
  end
end
