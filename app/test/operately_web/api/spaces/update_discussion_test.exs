defmodule OperatelyWeb.Api.Spaces.UpdateDiscussionTest do
  use OperatelyWeb.TurboCase
  use Operately.Support.Notifications

  import Operately.PeopleFixtures
  import Operately.GroupsFixtures
  import Operately.MessagesFixtures

  alias Operately.Repo
  alias Operately.Support.RichText
  alias Operately.Access.Binding
  alias Operately.Notifications
  alias Operately.Notifications.SubscriptionList

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:spaces, :update_discussion], %{})
    end
  end

  test "null uses the subscribed audience and an empty list sends no edit notifications", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_space_member(:subscriber, :space)
      |> Factory.log_in_person(:creator)

    attrs = %{title: "Original", content: RichText.rich_text("Initial body"), subscriber_ids: [ctx.subscriber.id], send_to_everyone: false}
    assert {:ok, message} = Operately.Operations.DiscussionPosting.run(ctx.creator, ctx.space, attrs)

    assert {200, _} = request(ctx.conn, message, title: "Silent edit", edit_notification_recipient_ids: [])
    assert notifications_count(action: "discussion_editing") == 0

    assert {200, _} = request(ctx.conn, message, title: "Notify subscribers", edit_notification_recipient_ids: nil)
    assert notifications_count(action: "discussion_editing") == 1
  end

  describe "company permissions" do
    @table [
      %{permissions: :view_access, expected: 403},
      %{permissions: :comment_access, expected: 403},
      %{permissions: :edit_access, expected: 200},
      %{permissions: :full_access, expected: 200},
    ]

    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.add_company_member(:person)
      |> Factory.log_in_person(:person)
    end

    tabletest @table do
      test "company member with #{@test.permissions} can #{if @test.expected == 200, do: "edit", else: "not edit"} discussion", ctx do
        ctx = Factory.add_space(ctx, :space, company_permissions: Binding.from_atom(@test.permissions))
        message = create_message(ctx.creator.id, ctx.space.id)

        assert {code, res} = request(ctx.conn, message)
        assert code == @test.expected

        case @test.expected do
          200 ->
            assert_discussion_edited(message)
          403 ->
            assert res.message == "You don't have permission to perform this action"
        end
      end
    end
  end

  describe "space permissions" do
    @table [
      %{space: :no_access,      expected: 404},
      %{space: :view_access,    expected: 403},
      %{space: :comment_access, expected: 403},
      %{space: :edit_access,    expected: 200},
      %{space: :full_access,    expected: 200},
    ]

    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})
      space = group_fixture(creator, %{company_id: ctx.company.id})

      Map.merge(ctx, %{creator_id: creator.id, space_id: space.id})
    end

    tabletest @table do
      test "space member with #{@test.space} can #{if @test.expected == 200, do: "edit", else: "not edit"} discussion", ctx do
        message = create_message(ctx.creator_id, ctx.space_id)
        add_person_to_space(ctx, Binding.from_atom(@test.space))

        assert {code, res} = request(ctx.conn, message)
        assert code == @test.expected

        case @test.expected do
          200 ->
            assert_discussion_edited(message)
          403 ->
            assert res.message == "You don't have permission to perform this action"
          404 ->
            assert res.message == "The requested resource was not found"
        end
      end
    end
  end

  describe "unpublished discussions" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_space_member(:viewer, :space, permissions: :view_access)
      |> Factory.add_space_member(:editor, :space, permissions: :edit_access)
      |> Factory.add_messages_board(:messages_board, :space)
      |> Factory.add_draft_message(:draft, :messages_board)
      |> Factory.add_message(:scheduled, :messages_board,
        state: :scheduled,
        scheduled_at: Operately.Time.days_from_now(1)
      )
    end

    test "space members with edit access can edit another person's draft", ctx do
      ctx = Factory.log_in_person(ctx, :editor)

      assert {200, _} = request(ctx.conn, ctx.draft)
      assert_discussion_edited(ctx.draft)
    end

    test "space members with view access cannot edit another person's draft", ctx do
      ctx = Factory.log_in_person(ctx, :viewer)

      assert {403, _} = request(ctx.conn, ctx.draft)
    end

    test "space members with edit access can edit another person's scheduled discussion", ctx do
      ctx = Factory.log_in_person(ctx, :editor)

      Oban.Testing.with_testing_mode(:manual, fn ->
        scheduled_at = ctx.scheduled.scheduled_at

        assert {200, _} = request(ctx.conn, ctx.scheduled)
        assert_discussion_edited(ctx.scheduled)

        scheduled = Repo.reload(ctx.scheduled)
        assert scheduled.state == :scheduled
        assert scheduled.scheduled_at == scheduled_at
      end)
    end

    test "space members with edit access cannot publish another person's draft", ctx do
      ctx = Factory.log_in_person(ctx, :editor)

      assert {403, _} = request(ctx.conn, ctx.draft, state: "published")
      assert Repo.reload(ctx.draft).state == :draft
    end

    test "space members with edit access cannot publish another person's scheduled discussion", ctx do
      ctx = Factory.log_in_person(ctx, :editor)

      assert {403, _} = request(ctx.conn, ctx.scheduled, state: "published")
      assert Repo.reload(ctx.scheduled).state == :scheduled
    end

    test "authors can publish their own draft", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, _} = request(ctx.conn, ctx.draft, state: "published")
      assert Repo.reload(ctx.draft).state == :published
    end
  end

  describe "space_discussions/update functionality" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      Operately.Companies.add_owner(ctx.company_creator, ctx.person.id)

      ctx
    end

    test "edits discussion", ctx do
      message = create_message(ctx.person.id, ctx.company.company_space_id)

      assert {200, _} = request(ctx.conn, message)
      assert_discussion_edited(message)
    end

    test "rejects rescheduling a discussion for now or earlier", ctx do
      message = create_message(ctx.person.id, ctx.company.company_space_id)

      {:ok, draft} =
        Ecto.Changeset.change(message, %{state: :draft, published_at: nil})
        |> Repo.update()

      for scheduled_at <- [DateTime.utc_now(), DateTime.add(DateTime.utc_now(), -1, :second)] do
        assert {400, res} =
                 mutation(ctx.conn, [:spaces, :update_discussion], %{
                   id: Paths.message_id(draft),
                   title: "Invalid schedule",
                   body: RichText.rich_text("Content", :as_string),
                   scheduled_at: DateTime.to_iso8601(scheduled_at)
                 })

        assert res.message == "Scheduled time must be in the future"
      end
    end

    test "mentioned people are added to subscriptions list", ctx do
      message = create_message(ctx.person.id, ctx.company.company_space_id)

      {:ok, list} = SubscriptionList.get(:system, parent_id: message.id, opts: [
        preload: :subscriptions
      ])

      subscriptions = Enum.filter(list.subscriptions, &(&1.person_id != ctx.person.id))
      assert subscriptions == []

      assert {200, _} = mutation(ctx.conn, [:spaces, :update_discussion], %{
        id: Paths.message_id(message),
        title: "New title",
        body: RichText.rich_text(mentioned_people: [ctx.company_creator]),
      })

      subscriptions =
        Notifications.list_subscriptions(list)
        |> Enum.filter(&(&1.person_id != ctx.person.id))

      assert length(subscriptions) == 1
      assert hd(subscriptions).person_id == ctx.company_creator.id
    end
  end

  #
  # Steps
  #

  defp request(conn, message, attrs \\ []) do
    mutation(conn, [:spaces, :update_discussion], Map.merge(%{
      id: Paths.message_id(message),
      title: "New title",
      body: RichText.rich_text("New body", :as_string),
    }, Map.new(attrs)))
  end

  defp assert_discussion_edited(message) do
    message = Repo.reload(message)

    assert message.title == "New title"
    assert message.body == RichText.rich_text("New body")
  end

  #
  # Helpers
  #

  defp add_person_to_space(ctx, access_level) do
    Operately.Groups.add_members(ctx.person, ctx.space_id, [%{
      id: ctx.person.id,
      access_level: access_level,
    }])
  end

  defp create_message(person_id, space_id) do
      board = messages_board_fixture(space_id)
      message_fixture(person_id, board.id)
  end
end
