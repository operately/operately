defmodule OperatelyWeb.Api.Spaces.GetDiscussionTest do
  use OperatelyWeb.TurboCase

  import Operately.PeopleFixtures
  import Operately.GroupsFixtures
  import Operately.MessagesFixtures
  import Operately.NotificationsFixtures
  import Operately.ActivitiesFixtures

  alias Operately.Access.Binding
  alias Operately.Notifications.SubscriptionList

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = query(ctx.conn, [:spaces, :get_discussion], %{})
    end
  end

  test "potential subscribers exclude space members without discussion access", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space, company_permissions: Binding.no_access())
      |> Factory.add_space_member(:eligible, :space)
      |> Factory.add_space_member(:restricted, :space)
      |> Factory.log_in_person(:creator)

    attrs = %{title: "Original", content: Operately.Support.RichText.rich_text("Body"), subscriber_ids: [], send_to_everyone: true}
    assert {:ok, message} = Operately.Operations.DiscussionPosting.run(ctx.creator, ctx.space, attrs)
    assert {:ok, _} =
             Operately.Operations.GroupMembersPermissionsEditing.run(ctx.creator, ctx.space, [%{id: ctx.restricted.id, access_level: Binding.no_access()}])

    assert {200, %{discussion: %{potential_subscribers: subscribers}}} =
             query(ctx.conn, [:spaces, :get_discussion], %{id: Paths.message_id(message), include_potential_subscribers: true})

    assert MapSet.new(subscribers, & &1.person.id) == MapSet.new([Paths.person_id(ctx.creator), Paths.person_id(ctx.eligible)])
  end

  describe "permissions" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})

      Map.merge(ctx, %{creator: creator})
    end

    test "(company space) - company members have access", ctx do
      message = create_message(ctx.creator.id,  ctx.company.company_space_id)

      assert {200, res} = query(ctx.conn, [:spaces, :get_discussion], %{id: Paths.message_id(message)})
      assert_message(res)
    end

    test "company members have no access", ctx do
      space = create_space(ctx, company_access: Binding.no_access())
      message = create_message(ctx.creator.id,  space.id)

      assert {404, %{message: msg} = _res} = query(ctx.conn, [:spaces, :get_discussion], %{id: Paths.message_id(message)})
      assert msg == "The requested resource was not found"
    end

    test "company members have access", ctx do
      space = create_space(ctx, company_access: Binding.view_access())
      message = create_message(ctx.creator.id,  space.id)

      assert {200, res} = query(ctx.conn, [:spaces, :get_discussion], %{id: Paths.message_id(message)})
      assert_message(res)
    end

    test "space members have access", ctx do
      space = create_space(ctx, company_access: Binding.no_access())
      message = create_message(ctx.creator.id,  space.id)
      add_person_to_space(ctx, space)

      assert {200, res} = query(ctx.conn, [:spaces, :get_discussion], %{id: Paths.message_id(message)})
      assert_message(res)
    end
  end

  test "a project discussion is outside the space endpoint even for its author", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space, champion: :creator)
      |> Factory.log_in_person(:creator)

    message = message_fixture(ctx.creator.id, nil, project_id: ctx.project.id)

    assert {:ok, _} = Operately.Messages.Message.get(ctx.creator, id: message.id)
    assert {404, _} = query(ctx.conn, [:spaces, :get_discussion], %{id: Paths.message_id(message)})
  end

  describe "unpublished discussions" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.add_company_member(:member)
      |> Factory.add_space(:space)
      |> Factory.add_space_member(:space_member, :space, permissions: :view_access)
      |> Factory.add_messages_board(:messages_board, :space)
      |> Factory.add_draft_message(:draft, :messages_board)
      |> Factory.add_message(:scheduled, :messages_board,
        state: :scheduled,
        scheduled_at: Operately.Time.days_from_now(1)
      )
    end

    test "space members can retrieve another person's draft", ctx do
      ctx = Factory.log_in_person(ctx, :space_member)

      assert {200, res} = query(ctx.conn, [:spaces, :get_discussion], %{id: Paths.message_id(ctx.draft)})
      assert res.discussion.id == Paths.message_id(ctx.draft)
    end

    test "space members can retrieve another person's scheduled discussion", ctx do
      ctx = Factory.log_in_person(ctx, :space_member)

      assert {200, res} = query(ctx.conn, [:spaces, :get_discussion], %{id: Paths.message_id(ctx.scheduled)})
      assert res.discussion.id == Paths.message_id(ctx.scheduled)
    end

    test "people without space access cannot retrieve a draft", ctx do
      ctx = Factory.log_in_person(ctx, :member)

      assert {404, _} = query(ctx.conn, [:spaces, :get_discussion], %{id: Paths.message_id(ctx.draft)})
    end

    test "people without space access cannot retrieve a scheduled discussion", ctx do
      ctx = Factory.log_in_person(ctx, :member)

      assert {404, _} = query(ctx.conn, [:spaces, :get_discussion], %{id: Paths.message_id(ctx.scheduled)})
    end

    test "authors can retrieve their own draft", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = query(ctx.conn, [:spaces, :get_discussion], %{id: Paths.message_id(ctx.draft)})
      assert res.discussion.id == Paths.message_id(ctx.draft)
    end
  end

  describe "space_discussions/get functionality" do
    setup :register_and_log_in_account

    test "include_unread_notifications", ctx do
      message = create_message(ctx.person.id, ctx.company.company_space_id)
      a = activity_fixture(author_id: ctx.person.id, action: "discussion_posting", content: %{discussion_id: message.id})
      n = notification_fixture(person_id: ctx.person.id, read: false, activity_id: a.id)

      assert {200, res} = query(ctx.conn, [:spaces, :get_discussion], %{id: Paths.message_id(message)})
      assert res.discussion.notifications == []

      assert {200, res} = query(ctx.conn, [:spaces, :get_discussion], %{
        id: Paths.message_id(message),
        include_unread_notifications: true,
      })

      assert length(res.discussion.notifications) == 1
      assert Serializer.serialize(n) == hd(res.discussion.notifications)
    end

    test "include_space", ctx do
      message = create_message(ctx.person.id, ctx.company.company_space_id)

      assert {200, res} = query(ctx.conn, [:spaces, :get_discussion], %{id: Paths.message_id(message)})
      assert res.discussion.space == nil

      assert {200, res} = query(ctx.conn, [:spaces, :get_discussion], %{id: Paths.message_id(message), include_space: true})

      space = Operately.Groups.get_group!(ctx.company.company_space_id)
      assert res.discussion.space == Serializer.serialize(space, level: :essential)
    end

    test "include_author", ctx do
      message = create_message(ctx.person.id, ctx.company.company_space_id)

      assert {200, res} = query(ctx.conn, [:spaces, :get_discussion], %{id: Paths.message_id(message)})
      assert res.discussion.author == nil

      assert {200, res} = query(ctx.conn, [:spaces, :get_discussion], %{id: Paths.message_id(message), include_author: true})
      assert res.discussion.author == Serializer.serialize(ctx.person, level: :essential)
    end

    test "include_reactions", ctx do
      message = create_message(ctx.person.id, ctx.company.company_space_id)

      assert {200, res} = query(ctx.conn, [:spaces, :get_discussion], %{id: Paths.message_id(message)})
      assert res.discussion.reactions == nil

      assert {200, res} = query(ctx.conn, [:spaces, :get_discussion], %{id: Paths.message_id(message), include_reactions: true})
      assert res.discussion.reactions == []

      {:ok, reaction} = Operately.Updates.create_reaction(%{
        person_id: ctx.person.id,
        entity_id: message.id,
        entity_type: :message,
        emoji: "👍"
      })

      reaction = Operately.Repo.preload(reaction, [:person])

      assert {200, res} = query(ctx.conn, [:spaces, :get_discussion], %{id: Paths.message_id(message), include_reactions: true})
      assert res.discussion.reactions == [Serializer.serialize(reaction, level: :essential)]
    end

    test "include_potential_subscribers", ctx do
      ctx =
        ctx
        |> Factory.add_company_member(:creator)
        |> Factory.log_in_person(:creator)
        |> Factory.add_space(:space)
        |> Factory.add_space_member(:member1, :space)
        |> Factory.add_space_member(:member2, :space)
        |> Factory.add_space_member(:member3, :space)
        |> Factory.add_messages_board(:messages_board, :space)
        |> Factory.add_message(:message, :messages_board)

      {:ok, list} = SubscriptionList.get(:system, parent_id: ctx.message.id)
      subscription_fixture(%{subscription_list_id: list.id, person_id: ctx.creator.id})

      assert {200, res} = query(ctx.conn, [:spaces, :get_discussion], %{id: Paths.message_id(ctx.message)})

      refute res.discussion.potential_subscribers

      assert {200, res} = query(ctx.conn, [:spaces, :get_discussion], %{
        id: Paths.message_id(ctx.message),
        include_potential_subscribers: true,
      })
      subs = res.discussion.potential_subscribers

      assert length(subs) == 4

      # creator is has subscription
      creator = Enum.find(subs, &(&1.person.id == Paths.person_id(ctx.creator)))
      assert creator.is_subscribed
      refute creator.priority

      # space members are potential subscribers
      [ctx.member1, ctx.member2, ctx.member3]
      |> Enum.each(fn p ->
        sub = Enum.find(subs, &(&1.person.id == Paths.person_id(p)))
        refute sub.is_subscribed
        refute sub.priority
      end)
    end
  end

  #
  # Helpers
  #

  defp assert_message(res) do
    assert res.discussion.title
    assert res.discussion.body
  end

  defp create_space(ctx, opts) do
    group_fixture(ctx.creator, %{
      company_id: ctx.company.id,
      company_permissions: Keyword.get(opts, :company_access, Binding.no_access())
    })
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
end
