defmodule OperatelyWeb.Mcp.Tools.Projects.DiscardDiscussionTest do
  use Operately.DataCase, async: true

  alias Operately.Support.Factory
  alias OperatelyWeb.Mcp.ToolConnHelper
  alias OperatelyWeb.Mcp.Tools.Projects.DiscardDiscussion
  alias OperatelyWeb.Paths

  test "discard an unpublished project discussion by its public ID" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_discussion(:discussion, :project, scheduled_at: Operately.Time.days_from_now(1))

    id = Paths.message_id(ctx.discussion)
    inputs = %{"discussion_id" => id}
    other_company = ToolConnHelper.fresh_context()
    assert {:error, :not_found} = DiscardDiscussion.call(ToolConnHelper.conn(other_company), inputs)
    assert {:ok, %{success: true}} = DiscardDiscussion.call(ToolConnHelper.conn(ctx), inputs)
    refute ToolConnHelper.reload(ctx.discussion)
  end
end
