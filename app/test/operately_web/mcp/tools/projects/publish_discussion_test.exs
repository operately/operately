defmodule OperatelyWeb.Mcp.Tools.Projects.PublishDiscussionTest do
  use Operately.DataCase, async: true

  alias Operately.Support.Factory
  alias OperatelyWeb.Mcp.ToolConnHelper
  alias OperatelyWeb.Mcp.Tools.Projects.PublishDiscussion
  alias OperatelyWeb.Paths

  test "publish an unpublished project discussion by its public ID" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_discussion(:discussion, :project, post_as_draft: true)

    id = Paths.message_id(ctx.discussion)
    inputs = %{"discussion_id" => id}
    other_company = ToolConnHelper.fresh_context()
    assert {:error, :not_found} = PublishDiscussion.call(ToolConnHelper.conn(other_company), inputs)
    assert {:ok, %{discussion: %{id: ^id}}} = PublishDiscussion.call(ToolConnHelper.conn(ctx), inputs)
    assert ToolConnHelper.reload(ctx.discussion).state == :published
  end
end
