defmodule OperatelyWeb.Mcp.Tools.Spaces.ListDiscussionsTest do
  use Operately.DataCase, async: true

  import Operately.CompaniesFixtures
  import Operately.GroupsFixtures
  import Operately.MessagesFixtures
  import Operately.PeopleFixtures

  alias Operately.Access.Binding
  alias Operately.Operations.GroupMemberRemoving
  alias Operately.People
  alias Operately.Support.Factory
  alias OperatelyWeb.Mcp.ToolConnHelper
  alias OperatelyWeb.Mcp.Tools.Spaces.ListDiscussions
  alias OperatelyWeb.Paths

  test "call/2 returns discussions for one space" do
    account = account_fixture()
    company = company_fixture(%{company_name: "MCP Company"}, account)
    me = People.get_person(account, company)
    space = group_fixture(me, %{company_id: company.id, name: "Roadmap Space"})
    board = messages_board_fixture(space.id)
    message = message_fixture(me.id, board.id, title: "Roadmap Discussion")

    conn = ToolConnHelper.conn_with_assigns(account, company, me)

    assert {:ok, %{discussions: discussions}} = ListDiscussions.call(conn, %{"space_id" => Paths.space_id(space)})
    assert Enum.map(discussions, & &1.id) == [Paths.message_id(message)]
  end

  test "call/2 forwards pagination and continuation cursors", ctx do
    ctx = ctx |> Factory.setup() |> Factory.add_space(:space) |> Factory.add_messages_board(:board, :space) |> Factory.preload(:creator, :account)
    for _ <- 1..21, do: message_fixture(ctx.creator.id, ctx.board.id)
    conn = ToolConnHelper.conn_with_assigns(ctx.creator.account, ctx.company, ctx.creator)
    args = %{"space_id" => Paths.space_id(ctx.space), "paginate" => true}

    assert {:ok, first} = ListDiscussions.call(conn, args)
    assert length(first.discussions) == 20
    assert {:ok, %{discussions: [last], next_cursor: nil}} = ListDiscussions.call(conn, Map.put(args, "cursor", first.next_cursor))
    refute Enum.any?(first.discussions, &(&1.id == last.id))
    assert {:error, :invalid_arguments} = ListDiscussions.call(conn, Map.put(args, "cursor", 42))
  end

  test "call/2 returns an author's drafts only while they have space view access", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space, company_permissions: Binding.no_access())
      |> Factory.add_space_member(:author, :space, permissions: :view_access)
      |> Factory.preload(:author, :account)
      |> Factory.add_messages_board(:messages_board, :space)

    ctx = Factory.add_draft_message(ctx, :draft, :messages_board, creator: ctx.author)
    conn = ToolConnHelper.conn_with_assigns(ctx.author.account, ctx.company, ctx.author)
    draft_id = Paths.message_id(ctx.draft)
    args = %{"space_id" => Paths.space_id(ctx.space)}

    assert {:ok, %{my_drafts: [%{id: ^draft_id}]}} = ListDiscussions.call(conn, args)

    assert {:ok, _} = GroupMemberRemoving.run(ctx.creator, ctx.space, ctx.author.id)

    assert {:ok, %{my_drafts: []}} = ListDiscussions.call(conn, args)
  end
end
