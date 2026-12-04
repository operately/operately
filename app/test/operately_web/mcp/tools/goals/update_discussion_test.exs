defmodule OperatelyWeb.Mcp.Tools.Goals.UpdateDiscussionTest do
  use Operately.DataCase, async: true

  alias Operately.Support.Factory
  alias OperatelyWeb.Mcp.Tools.Goals.UpdateDiscussion
  alias OperatelyWeb.Mcp.ToolConnHelper
  alias OperatelyWeb.Paths

  test "changes the schedule without resending content" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_goal(:goal, :space)
      |> Factory.add_goal_discussion(:draft, :goal, post_as_draft: true)

    conn = ToolConnHelper.conn(ctx)
    inputs = %{"discussion_id" => Paths.message_id(ctx.draft)}

    for days <- [1, 2] do
      time = Operately.Time.days_from_now(days) |> DateTime.truncate(:second)
      assert {:ok, _} = UpdateDiscussion.call(conn, Map.put(inputs, "scheduled_at", DateTime.to_iso8601(time)))
      assert %{state: :scheduled, scheduled_at: ^time} = scheduled = ToolConnHelper.reload(ctx.draft)
      assert scheduled.title == ctx.draft.title
      assert scheduled.body == ctx.draft.body
    end

    assert {:ok, _} = UpdateDiscussion.call(conn, Map.put(inputs, "state", "draft"))
    assert %{state: :draft, scheduled_at: nil} = ToolConnHelper.reload(ctx.draft)
  end

  test "call/2 updates a goal discussion" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_goal(:goal, :space)
      |> Factory.add_goal_discussion(:discussion, :goal)

    assert {:ok, %{}} =
             UpdateDiscussion.call(ToolConnHelper.conn(ctx), %{
               "discussion_id" => Paths.message_id(ctx.discussion),
               "title" => "Updated goal discussion",
               "content" => "Updated goal discussion content"
             })

    discussion = ToolConnHelper.reload(ctx.discussion)

    assert discussion.title == "Updated goal discussion"
    assert ToolConnHelper.rich_text_to_string(discussion.body) == "Updated goal discussion content"
  end
end
