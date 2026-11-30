defmodule OperatelyWeb.Mcp.Tools.Projects.GetDiscussionTest do
  use Operately.DataCase, async: true

  alias Operately.Support.Factory
  alias OperatelyWeb.Mcp.ToolConnHelper
  alias OperatelyWeb.Mcp.Tools.Projects.GetDiscussion
  alias OperatelyWeb.Paths

  test "call/2 returns one discussion with comments" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_discussion(:discussion, :project)

    reply = Operately.CommentsFixtures.comment_fixture(ctx.creator, %{entity_id: ctx.discussion.id, entity_type: :message})
    conn = ToolConnHelper.conn_with_assigns(ctx.account, ctx.company, ctx.creator)

    assert {:ok, %{discussion: discussion}} = GetDiscussion.call(conn, %{"discussion_id" => Paths.comment_thread_id(ctx.discussion)})
    assert discussion.id == Paths.comment_thread_id(ctx.discussion)
    assert discussion.__typename == "discussion"
    assert ToolConnHelper.rich_text_to_string(discussion.body) == "Hello"
    assert Enum.map(discussion.comments, & &1.id) == [Paths.comment_id(reply)]
  end
end
