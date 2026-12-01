defmodule OperatelyWeb.Mcp.Tools.Projects.ListDiscussionsTest do
  use Operately.DataCase, async: true

  import Operately.MessagesFixtures, only: [message_fixture: 3]

  alias Operately.Support.Factory
  alias OperatelyWeb.Mcp.ToolConnHelper
  alias OperatelyWeb.Mcp.Tools.Projects.ListDiscussions
  alias OperatelyWeb.Paths

  test "lists published discussions and includes only the caller's unpublished discussions on request" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_space_member(:member, :space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_discussion(:discussion, :project)

    draft = message_fixture(ctx.creator.id, nil, project_id: ctx.project.id, state: :draft)
    scheduled = message_fixture(ctx.creator.id, nil, project_id: ctx.project.id, state: :scheduled, scheduled_at: Operately.Time.days_from_now(1))
    message_fixture(ctx.member.id, nil, project_id: ctx.project.id, state: :draft)

    conn = ToolConnHelper.conn(ctx)
    args = %{"project_id" => Paths.project_id(ctx.project)}
    assert {:ok, %{discussions: [published]}} = ListDiscussions.call(conn, args)
    assert published.id == Paths.message_id(ctx.discussion)

    assert {:ok, %{discussions: discussions}} = ListDiscussions.call(conn, Map.put(args, "include_my_drafts", true))
    assert Enum.sort(Enum.map(discussions, & &1.id)) == Enum.sort([published.id, Paths.message_id(draft), Paths.message_id(scheduled)])
  end
end
