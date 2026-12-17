defmodule OperatelyWeb.Api.Spaces.ListDiscussionsTest do
  use OperatelyWeb.TurboCase

  import Operately.GroupsFixtures
  import Operately.PeopleFixtures
  import Operately.MessagesFixtures

  alias Operately.Access.Binding
  alias Operately.Groups
  alias Operately.Operations.GroupMemberRemoving
  alias Operately.Support.RichText
  alias Operately.Time
  alias OperatelyWeb.Api.Helpers

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = query(ctx.conn, [:spaces, :list_discussions], %{})
    end
  end

  describe "permissions" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})

      Map.merge(ctx, %{creator: creator})
    end

    test "company space - company members have access", ctx do
      messages = Enum.map(1..3, fn _ ->
        create_message(ctx.creator.id, ctx.company.company_space_id)
      end)
      space = Operately.Groups.get_group!(ctx.company.company_space_id)

      assert {200, res} = query(ctx.conn, [:spaces, :list_discussions], %{space_id: Paths.space_id(space)})
      assert_messages(res, messages)
    end

    test "company members have no access", ctx do
      space = create_space(ctx, company_permissions: Binding.no_access())
      Enum.each(1..3, fn _ ->
        create_message(ctx.creator.id, space.id)
      end)

      assert {200, res} = query(ctx.conn, [:spaces, :list_discussions], %{space_id: Paths.space_id(space)})
      assert length(res.discussions) == 0
    end

    test "company members have access", ctx do
      space = create_space(ctx, company_permissions: Binding.view_access())
      messages = Enum.map(1..3, fn _ ->
        create_message(ctx.creator.id, space.id)
      end)

      assert {200, res} = query(ctx.conn, [:spaces, :list_discussions], %{space_id: Paths.space_id(space)})
      assert_messages(res, messages)
    end

    test "space members have access", ctx do
      space = create_space(ctx, company_permissions: Binding.no_access())
      messages = Enum.map(1..3, fn _ ->
        create_message(ctx.creator.id, space.id)
      end)

      assert {200, res} = query(ctx.conn, [:spaces, :list_discussions], %{space_id: Paths.space_id(space)})
      assert length(res.discussions) == 0

      add_person_to_space(ctx, space)

      assert {200, res} = query(ctx.conn, [:spaces, :list_discussions], %{space_id: Paths.space_id(space)})
      assert_messages(res, messages)
    end
  end

  test "authors can list their latest draft only while they have space view access", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space, company_permissions: Binding.no_access())
      |> Factory.add_space_member(:author, :space, permissions: :edit_access)
      |> Factory.add_space_member(:editor, :space, permissions: :edit_access)
      |> Factory.add_messages_board(:messages_board, :space)

    ctx = Factory.add_draft_message(ctx, :draft, :messages_board, creator: ctx.author)
    %{conn: author_conn} = Factory.log_in_person(ctx, :author)
    %{conn: editor_conn} = Factory.log_in_person(ctx, :editor)
    draft_id = Paths.message_id(ctx.draft)
    inputs = %{space_id: Paths.space_id(ctx.space), include_my_drafts: true}

    assert {200, %{my_drafts: [%{id: ^draft_id}]}} = query(author_conn, [:spaces, :list_discussions], inputs)

    assert {:ok, _} = GroupMemberRemoving.run(ctx.creator, ctx.space, ctx.author.id)

    title = "Updated draft title"
    body = RichText.rich_text("Updated draft body")

    assert {200, _} =
             mutation(editor_conn, [:spaces, :update_discussion], %{id: draft_id, title: title, body: Jason.encode!(body)})

    assert {200, %{my_drafts: []}} = query(author_conn, [:spaces, :list_discussions], inputs)

    assert {:ok, _} = Groups.add_members(ctx.creator, ctx.space.id, [%{id: ctx.author.id, access_level: Binding.view_access()}])

    assert {200, %{my_drafts: [restored_draft]}} = query(author_conn, [:spaces, :list_discussions], inputs)
    assert Helpers.decode_id(restored_draft.id) == {:ok, ctx.draft.id}
    assert restored_draft.title == title
    assert Jason.decode!(restored_draft.body) == body
  end

  describe "space_discussions/list functionality" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_messages_board(:messages_board, :space)
      |> Factory.add_message(:message, :messages_board)
      |> Factory.preload(:message, :space)
      |> Factory.add_comment(:comment1, :message)
      |> Factory.add_comment(:comment2, :message)
      |> Factory.log_in_person(:creator)
    end

    test "discussions are sorted by published_at desc", ctx do
      ctx = Enum.reduce(1..3, ctx, fn i, ctx -> Factory.add_message(ctx, :"message#{i}", :messages_board) end)

      update_published_at(ctx.message1, Time.days_ago(10))
      update_published_at(ctx.message2, Time.days_ago(2))
      update_published_at(ctx.message3, Time.days_ago(5))

      assert {200, res} = query(ctx.conn, [:spaces, :list_discussions], %{space_id: Paths.space_id(ctx.space)})

      assert length(res.discussions) == 4
      assert Enum.at(res.discussions, 0).id == OperatelyWeb.Paths.message_id(ctx.message)
      assert Enum.at(res.discussions, 1).id == OperatelyWeb.Paths.message_id(ctx.message2)
      assert Enum.at(res.discussions, 2).id == OperatelyWeb.Paths.message_id(ctx.message3)
      assert Enum.at(res.discussions, 3).id == OperatelyWeb.Paths.message_id(ctx.message1)
    end

    test "pages through scheduled and published discussions with tied timestamps", ctx do
      scheduled_at = Time.days_from_now(1)
      scheduled = for _ <- 1..21, do: message_fixture(ctx.creator.id, ctx.messages_board.id, state: :scheduled, scheduled_at: scheduled_at)
      published = for _ <- 1..20, do: message_fixture(ctx.creator.id, ctx.messages_board.id)
      Enum.each(published, &update_published_at(&1, ctx.message.published_at))
      draft = message_fixture(ctx.creator.id, ctx.messages_board.id, state: :draft)
      inputs = %{space_id: Paths.space_id(ctx.space), paginate: true, include_my_drafts: true}

      assert {200, first} = query(ctx.conn, [:spaces, :list_discussions], inputs)
      assert length(first.discussions) == 20
      assert Enum.map(first.my_drafts, & &1.id) == [Paths.message_id(draft)]
      assert {200, second} = query(ctx.conn, [:spaces, :list_discussions], Map.put(inputs, :cursor, first.next_cursor))
      assert length(second.discussions) == 20
      assert second.my_drafts == []
      assert {200, last} = query(ctx.conn, [:spaces, :list_discussions], Map.put(inputs, :cursor, second.next_cursor))
      assert length(last.discussions) == 2
      assert last.next_cursor == nil

      expected = Enum.sort_by(scheduled, & &1.id, :desc) ++ Enum.sort_by([ctx.message | published], & &1.id, :desc)
      assert Enum.map(first.discussions ++ second.discussions ++ last.discussions, & &1.id) == Enum.map(expected, &Paths.message_id/1)

      assert {200, all} = query(ctx.conn, [:spaces, :list_discussions], %{space_id: inputs.space_id})
      assert length(all.discussions) == 42
      assert all.next_cursor == nil
    end

    test "a full final page has no cursor, even if the preceding discussion is deleted", ctx do
      messages = for _ <- 1..39, do: message_fixture(ctx.creator.id, ctx.messages_board.id)
      Enum.each(messages, &update_published_at(&1, ctx.message.published_at))
      inputs = %{space_id: Paths.space_id(ctx.space), paginate: true}
      assert {200, first} = query(ctx.conn, [:spaces, :list_discussions], inputs)
      {newer, older} = Enum.sort_by([ctx.message | messages], & &1.id, :desc) |> Enum.split(20)
      Operately.Repo.delete!(List.last(newer))
      assert {200, last} = query(ctx.conn, [:spaces, :list_discussions], Map.put(inputs, :cursor, first.next_cursor))
      assert Enum.map(last.discussions, & &1.id) == Enum.map(older, &Paths.message_id/1)
      assert last.next_cursor == nil
    end

    test "rejects an invalid cursor", ctx do
      assert {400, _} = query(ctx.conn, [:spaces, :list_discussions], %{space_id: Paths.space_id(ctx.space), paginate: true, cursor: "bogus"})
    end

    test "with no includes", ctx do
      assert {200, res} = query(ctx.conn, [:spaces, :list_discussions], %{space_id: Paths.space_id(ctx.space)})

      assert length(res.discussions) == 1

      discussion = hd(res.discussions)

      refute discussion.author
      refute discussion.comments_count
    end

    test "include_author", ctx do
      assert {200, res} = query(ctx.conn, [:spaces, :list_discussions], %{
        space_id: Paths.space_id(ctx.space),
        include_author: true
      })
      discussion = hd(res.discussions)

      assert discussion.author == Serializer.serialize(ctx.creator)
    end

    test "include_comments_count", ctx do
      assert {200, res} = query(ctx.conn, [:spaces, :list_discussions], %{
        space_id: Paths.space_id(ctx.space),
        include_comments_count: true
      })
      discussion = hd(res.discussions)

      assert discussion.comments_count == 2
    end

    test "scheduled discussions are listed first for the author and excluded from my_drafts", ctx do
      scheduled =
        message_fixture(ctx.creator.id, ctx.messages_board.id, state: :scheduled, scheduled_at: Operately.Time.days_from_now(1))

      draft = message_fixture(ctx.creator.id, ctx.messages_board.id, state: :draft)

      assert {200, res} = query(ctx.conn, [:spaces, :list_discussions], %{
        space_id: Paths.space_id(ctx.space),
        include_my_drafts: true
      })

      assert hd(res.discussions).id == Paths.message_id(scheduled)
      assert Enum.any?(res.my_drafts, &(&1.id == Paths.message_id(draft)))
      refute Enum.any?(res.my_drafts, &(&1.id == Paths.message_id(scheduled)))
    end

    test "scheduled discussions are hidden from other people", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:other, :space)
        |> Factory.log_in_person(:other)

      scheduled =
        message_fixture(ctx.creator.id, ctx.messages_board.id, state: :scheduled, scheduled_at: Operately.Time.days_from_now(1))

      assert {200, res} = query(ctx.conn, [:spaces, :list_discussions], %{space_id: Paths.space_id(ctx.space)})

      refute Enum.any?(res.discussions, &(&1.id == Paths.message_id(scheduled)))
    end
  end

  #
  # Helpers
  #

  defp assert_messages(res, messages) do
    assert length(res.discussions) == length(messages)
    Enum.each(res.discussions, fn m ->
      assert Enum.find(messages, &(Paths.message_id(&1) == m.id))
      assert m.body
      assert m.title
    end)
  end

  defp create_space(ctx, attrs) do
    group_fixture(ctx.creator, Enum.into(attrs, %{company_id: ctx.company.id}))
  end

  defp add_person_to_space(ctx, space) do
    Operately.Groups.add_members(ctx.person, space.id, [%{
      id: ctx.person.id,
      access_level: Binding.view_access(),
    }])
  end

  defp create_message(creator_id, space_id) do
    board = messages_board_fixture(space_id)
    message_fixture(creator_id, board.id)
  end

  defp update_published_at(message, value) do
    message
    |> Ecto.Changeset.change(%{published_at: value})
    |> Operately.Repo.update()
  end
end
