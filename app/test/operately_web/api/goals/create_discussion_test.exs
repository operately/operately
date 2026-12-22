defmodule OperatelyWeb.Api.Goals.CreateDiscussionTest do
  use OperatelyWeb.TurboCase

  import Operately.PeopleFixtures
  import Operately.GroupsFixtures
  import Operately.GoalsFixtures
  import Operately.Support.RichText

  alias Operately.Access.Binding
  alias Operately.Support.RichText
  alias Operately.Notifications.SubscriptionList

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:goals, :create_discussion], %{})
    end
  end

  describe "permissions" do
    @table [
      %{company: :no_access,      space: :no_access,      goal: :full_access,    expected: 200},

      %{company: :no_access,      space: :comment_access, goal: :no_access,      expected: 403},
      %{company: :no_access,      space: :edit_access,    goal: :no_access,      expected: 200},
      %{company: :no_access,      space: :full_access,    goal: :no_access,      expected: 200},

      %{company: :comment_access, space: :no_access,      goal: :no_access,      expected: 403},
      %{company: :edit_access,    space: :no_access,      goal: :no_access,      expected: 200},
      %{company: :full_access,    space: :no_access,      goal: :no_access,      expected: 200},
    ]

    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})
      Map.merge(ctx, %{creator: creator})
    end

    tabletest @table do
      test "if caller has levels company=#{@test.company}, space=#{@test.space}, goal=#{@test.goal} on the goal, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        goal = create_goal(ctx, space, @test.company, @test.space, @test.goal)

        assert {code, res} = request(ctx.conn, goal)

        assert code == @test.expected

        case @test.expected do
          200 -> assert_discussion_created(res)
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "The requested resource was not found"
        end
      end
    end
  end

  describe "create_goal_discussion functionality" do
    setup :register_and_log_in_account

    test "it creates a goal discussion", ctx do
      person = ctx.person
      goal = goal_fixture(person, %{space_id: ctx.company.company_space_id})

      assert {200, res} = request(ctx.conn, goal)
      assert_discussion_created(res)
      message = fetch_discussion(res.discussion.id)
      assert message.goal_id == goal.id
      assert message.state == :published
      activity = Repo.get_by!(Operately.Activities.Activity, action: "goal_discussion_creation")
      assert activity.content["discussion_id"] == message.id
      assert is_nil(activity.comment_thread_id)
    end

    test "rejects a blank title", ctx do
      goal = goal_fixture(ctx.person, %{space_id: ctx.company.company_space_id})

      assert {400, _} = request(ctx.conn, goal, %{title: "  "})
      refute Repo.get_by(Operately.Messages.Message, goal_id: goal.id)
    end

    test "if goal does not exist, it returns an error", ctx do
      assert mutation(ctx.conn, [:goals, :create_discussion], %{
        goal_id: "goal-abc-#{Operately.ShortUuid.encode!(Ecto.UUID.generate())}",
        title: "Some title",
        message: rich_text("Hello World") |> Jason.encode!()
      }) == not_found_response()
    end
  end

  describe "scheduled discussions" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_goal(:goal, :space)
      |> Factory.log_in_person(:creator)
    end

    test "rejects a nested subscriber list without creating a discussion", ctx do
      scheduled_at = DateTime.add(DateTime.utc_now(:second), 1, :hour)

      assert request(ctx.conn, ctx.goal, %{
               scheduled_at: DateTime.to_iso8601(scheduled_at),
               subscriber_ids: [[]]
             }) == not_found_response()

      refute Repo.get_by(Operately.Messages.Message, goal_id: ctx.goal.id)
    end

    test "saves the scheduled time and selected subscriber from a flat list", ctx do
      ctx = Factory.add_company_member(ctx, :subscriber)
      scheduled_at = DateTime.add(DateTime.utc_now(:second), 1, :hour)

      assert {200, res} =
               request(ctx.conn, ctx.goal, %{
                 scheduled_at: DateTime.to_iso8601(scheduled_at),
                 subscriber_ids: [Paths.person_id(ctx.subscriber)]
               })

      discussion = fetch_discussion(res.discussion.id)
      assert discussion.state == :scheduled
      assert discussion.scheduled_at == scheduled_at
      assert Enum.any?(fetch_subscriptions(discussion.id), &(&1.person_id == ctx.subscriber.id))
    end
  end

  describe "subscriptions to notifications" do
    setup :register_and_log_in_account
    setup ctx do
      goal = goal_fixture(ctx.person, %{space_id: ctx.company.company_space_id})
      people = Enum.map(1..3, fn _ ->
        person_fixture(%{company_id: ctx.company.id})
      end)

      Map.merge(ctx, %{goal: goal, people: people})
    end

    test "creates subscription list for goal discussion", ctx do
      assert {200, res} = request(ctx.conn, ctx.goal, %{
        send_notifications_to_everyone: true,
        subscriber_ids: Enum.map(ctx.people, &(Paths.person_id(&1)))
      })

      discussion = fetch_discussion(res.discussion.id)

      {:ok, list} = SubscriptionList.get(:system, parent_id: discussion.id, opts: [preload: :subscriptions])

      assert list.parent_type == :message
      assert list.send_to_everyone
      assert length(list.subscriptions) == 4

      Enum.each([ctx.person | ctx.people], fn p ->
        assert Enum.filter(list.subscriptions, &(&1.person_id == p.id))
      end)

      assert discussion.subscription_list_id
    end

    test "adds mentioned people to subscription list", ctx do
      people = ctx.people ++ ctx.people ++ ctx.people
      content = RichText.rich_text(mentioned_people: people)

      assert {200, res} = request(ctx.conn, ctx.goal, %{
        message: content,
        send_notifications_to_everyone: false,
        subscriber_ids: [],
      })

      discussion = fetch_discussion(res.discussion.id)
      subscriptions = fetch_subscriptions(discussion.id)

      assert length(subscriptions) == 4

      Enum.each([ctx.person | ctx.people], fn p ->
        assert Enum.filter(subscriptions, &(&1.person_id == p.id))
      end)
    end

    test "doesn't create repeated subscription", ctx do
      people = [ctx.person | ctx.people]
      content = RichText.rich_text(mentioned_people: people)

      assert {200, res} = request(ctx.conn, ctx.goal, %{
        message: content,
        send_notifications_to_everyone: true,
        subscriber_ids: Enum.map(people, &(Paths.person_id(&1))),
      })

      discussion = fetch_discussion(res.discussion.id)
      subscriptions = fetch_subscriptions(discussion.id)

      assert length(subscriptions) == 4

      Enum.each(people, fn p ->
        assert Enum.filter(subscriptions, &(&1.person_id == p.id))
      end)
    end

    test "uses defaults for omitted optional inputs", ctx do
      assert {200, res} = request(ctx.conn, ctx.goal)

      discussion = fetch_discussion(res.discussion.id)
      {:ok, list} = SubscriptionList.get(:system, parent_id: discussion.id, opts: [preload: :subscriptions])

      refute list.send_to_everyone
      assert length(list.subscriptions) == 1
      assert hd(list.subscriptions).person_id == ctx.person.id
    end
  end

  #
  # Steps
  #

  defp request(conn, goal, attrs \\ %{}) do
    mutation(conn, [:goals, :create_discussion], Map.merge(%{
      goal_id: Paths.goal_id(goal),
      title: "Some title",
      message: rich_text("Hello World") |> Jason.encode!()
    }, attrs))
  end

  defp assert_discussion_created(res) do
    assert res.discussion
    assert res.discussion.id
    assert res.discussion.title == "Some title"
  end

  defp fetch_discussion(discussion_id) do
    {:ok, id} = OperatelyWeb.Api.Helpers.decode_id(discussion_id)
    Repo.get!(Operately.Messages.Message, id)
  end

  defp fetch_subscriptions(parent_id) do
    {:ok, list} = SubscriptionList.get(:system, parent_id: parent_id, opts: [preload: :subscriptions])

    list.subscriptions
  end

  #
  # Helpers
  #

  defp create_space(ctx) do
    group_fixture(ctx.creator, %{company_id: ctx.company.id, company_permissions: Binding.no_access()})
  end

  defp create_goal(ctx, space, company_members_level, space_members_level, goal_member_level) do
    goal_attrs = %{
      space_id: space.id,
      company_access_level: Binding.from_atom(company_members_level),
      space_access_level: Binding.from_atom(space_members_level),
    }

    goal_attrs = if goal_member_level != :no_access do
      Map.merge(goal_attrs, %{reviewer_id: ctx.person.id})
    else
      goal_attrs
    end

    goal = goal_fixture(ctx.creator, goal_attrs)

    if space_members_level != :no_access do
      {:ok, _} = Operately.Groups.add_members(ctx.creator, space.id, [%{
        id: ctx.person.id,
        access_level: Binding.from_atom(space_members_level)
      }])
    end

    Operately.Repo.preload(goal, :access_context)
  end
end
