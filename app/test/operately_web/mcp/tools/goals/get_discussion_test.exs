defmodule OperatelyWeb.Mcp.Tools.Goals.GetDiscussionTest do
  use Operately.DataCase, async: true

  alias Operately.Support.Factory
  alias OperatelyWeb.Mcp.ToolConnHelper
  alias OperatelyWeb.Mcp.Tools.Goals.GetDiscussion
  alias OperatelyWeb.Paths

  setup ctx do
    ctx |> Factory.setup() |> Factory.add_space(:space) |> Factory.add_goal(:goal, :space)
  end

  test "returns a published discussion and its replies by ID", ctx do
    ctx = Factory.add_goal_discussion(ctx, :discussion, :goal)
    reply = Operately.CommentsFixtures.comment_fixture(ctx.creator, %{entity_id: ctx.discussion.id, entity_type: :message})
    id = Paths.message_id(ctx.discussion)
    args = %{"discussion_id" => id}

    assert {:ok, %{discussion: %{id: ^id, comments: [comment]}}} = GetDiscussion.call(ToolConnHelper.conn(ctx), args)
    assert comment.id == Paths.comment_id(reply)
    assert {:error, :not_found} = GetDiscussion.call(ToolConnHelper.conn(Factory.setup(%{})), args)
  end

  test "only the author can reopen a scheduled discussion", ctx do
    ctx = Factory.add_space_member(ctx, :member, :space)
    scheduled = Operately.MessagesFixtures.message_fixture(ctx.creator.id, nil, goal_id: ctx.goal.id, state: :scheduled, scheduled_at: Operately.Time.days_from_now(1))
    id = Paths.message_id(scheduled)
    args = %{"discussion_id" => id}

    assert {:ok, %{discussion: %{id: ^id, state: :scheduled}}} = GetDiscussion.call(ToolConnHelper.conn(ctx), args)
    assert {:error, :not_found} = GetDiscussion.call(ToolConnHelper.conn_as(ctx, :member), args)
  end
end
