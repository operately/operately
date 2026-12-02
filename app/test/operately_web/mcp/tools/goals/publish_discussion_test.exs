defmodule OperatelyWeb.Mcp.Tools.Goals.PublishDiscussionTest do
  use Operately.DataCase, async: true

  alias Operately.Support.Factory
  alias OperatelyWeb.Mcp.ToolConnHelper
  alias OperatelyWeb.Mcp.Tools.Goals.PublishDiscussion
  alias OperatelyWeb.Paths

  test "publish an unpublished goal discussion by its public ID" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_goal(:goal, :space)
      |> Factory.add_goal_discussion(:discussion, :goal, post_as_draft: true)

    id = Paths.message_id(ctx.discussion)
    inputs = %{"discussion_id" => id}
    other_company = ToolConnHelper.fresh_context()
    assert {:error, :not_found} = PublishDiscussion.call(ToolConnHelper.conn(other_company), inputs)
    assert {:ok, %{discussion: %{id: ^id}}} = PublishDiscussion.call(ToolConnHelper.conn(ctx), inputs)
    assert ToolConnHelper.reload(ctx.discussion).state == :published
  end
end
