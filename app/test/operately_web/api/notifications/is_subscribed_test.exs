defmodule OperatelyWeb.Api.Notifications.IsSubscribedTest do
  use OperatelyWeb.TurboCase

  alias Operately.Access.Binding
  import Operately.KpisFixtures

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = query(ctx.conn, [:notifications, :is_subscribed], %{
        resource_id: "test",
        resource_type: "goal_update"
      })
    end
  end

  describe "permissions" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.add_company_member(:member)
      |> Factory.add_space(:default_space)
      |> Factory.add_goal(:goal1, :default_space, company_access: Binding.no_access())
      |> Factory.add_goal_update(:update1, :goal1, :creator)
      |> Factory.log_in_person(:member)
    end

    test "returns 404 for non-existent resource", ctx do
      assert {404, _} = query(ctx.conn, [:notifications, :is_subscribed], %{
        resource_id: Paths.goal_update_id(%{id: Ecto.UUID.generate(), inserted_at: DateTime.utc_now()}),
        resource_type: "goal_update"
      })
    end

    test "returns 404 when user does not have access to the resource", ctx do
      assert {404, _} = query(ctx.conn, [:notifications, :is_subscribed], %{
        resource_id: Paths.goal_update_id(ctx.update1),
        resource_type: "goal_update"
      })
    end
  end

  describe "is_resource_subscribed functionality" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.add_space(:default_space)
      |> Factory.add_goal(:goal1, :default_space)
      |> Factory.add_goal_update(:update1, :goal1, :creator)
      |> Factory.add_project(:project1, :default_space)
      |> Factory.add_project_check_in(:check_in1, :project1, :creator)
      |> Factory.add_messages_board(:board1, :default_space)
      |> Factory.add_message(:message1, :board1)
      |> Factory.create_space_task(:space_task1, :default_space)
      |> then(fn ctx ->
        Map.put(ctx, :kpi1, kpi_fixture(ctx.creator, %{space_id: ctx.default_space.id}))
      end)
      |> Factory.add_space_member(:person, :default_space)
      |> Factory.log_in_person(:person)
    end

    test "a project discussion can be subscribed to as a message", ctx do
      ctx = Factory.add_project_discussion(ctx, :discussion, :project1)
      resource = %{resource_type: "message", resource_id: Paths.message_id(ctx.discussion)}
      list = Repo.get!(Operately.Notifications.SubscriptionList, ctx.discussion.subscription_list_id)

      assert {200, %{subscribed: false}} = query(ctx.conn, [:notifications, :is_subscribed], resource)
      assert {200, _} = mutation(ctx.conn, [:notifications, :subscribe], %{type: "message", subscription_list_id: Paths.subscription_list_id(list)})
      assert {200, %{subscribed: true}} = query(ctx.conn, [:notifications, :is_subscribed], resource)
    end

    test "a project discussion still accepts the legacy thread subscription type", ctx do
      ctx = Factory.add_project_discussion(ctx, :discussion, :project1)
      resource = %{resource_type: "comment_thread", resource_id: Paths.comment_thread_id(ctx.discussion)}
      list = Repo.get!(Operately.Notifications.SubscriptionList, ctx.discussion.subscription_list_id)

      assert {200, %{subscribed: false}} = query(ctx.conn, [:notifications, :is_subscribed], resource)
      assert {200, _} = mutation(ctx.conn, [:notifications, :subscribe], %{type: "comment_thread", subscription_list_id: Paths.subscription_list_id(list)})
      assert {200, %{subscribed: true}} = query(ctx.conn, [:notifications, :is_subscribed], resource)
    end

    test "unpublished project and goal subscriptions require authorship as well as access", ctx do
      author_conn = Factory.log_in_person(ctx, :creator).conn
      for attrs <- [[project_id: ctx.project1.id, state: :draft], [goal_id: ctx.goal1.id, state: :scheduled]] do
        message = Operately.MessagesFixtures.message_fixture(ctx.creator.id, nil, attrs)
        resource = %{resource_type: "message", resource_id: Paths.message_id(message)}
        assert {404, _} = query(ctx.conn, [:notifications, :is_subscribed], resource)
        assert {200, _} = query(author_conn, [:notifications, :is_subscribed], resource)
        assert {404, _} = query(author_conn, [:notifications, :is_subscribed], %{resource | resource_type: "comment_thread"})
      end
    end

    test "a goal discussion that notifies everyone shows implicit recipients and lets them opt out", ctx do
      ctx = Factory.add_goal_discussion(ctx, :discussion, :goal1)
      list = Repo.get!(Operately.Notifications.SubscriptionList, ctx.discussion.subscription_list_id)
      list |> Ecto.Changeset.change(send_to_everyone: true) |> Repo.update!()
      id = Paths.message_id(ctx.discussion)
      resource = %{resource_type: "message", resource_id: id}
      person_id = Paths.person_id(ctx.person)

      assert {200, %{discussion: discussion}} = query(ctx.conn, [:goals, :get_discussion], %{id: id})
      assert Enum.any?(discussion.potential_subscribers, &(&1.person.id == person_id and &1.is_subscribed))
      assert {200, %{subscribed: true}} = query(ctx.conn, [:notifications, :is_subscribed], resource)
      assert {200, _} = mutation(ctx.conn, [:notifications, :unsubscribe], %{subscription_list_id: Paths.subscription_list_id(list)})
      assert {200, %{subscribed: false}} = query(ctx.conn, [:notifications, :is_subscribed], resource)
      refute ctx.person.id in Operately.Messages.Notifications.get_subscribers(ctx.discussion.id)
    end

    test "an activity thread can still be subscribed to", ctx do
      Factory.pause_project(ctx, :project1)
      activity = Repo.get_by!(Operately.Activities.Activity, action: "project_pausing")
      thread = Repo.get!(Operately.Comments.CommentThread, activity.comment_thread_id)
      list = Repo.get!(Operately.Notifications.SubscriptionList, thread.subscription_list_id)
      resource = %{resource_type: "comment_thread", resource_id: Paths.comment_thread_id(thread)}

      assert {200, %{subscribed: false}} = query(ctx.conn, [:notifications, :is_subscribed], resource)
      assert {200, _} = mutation(ctx.conn, [:notifications, :subscribe], %{type: "comment_thread", subscription_list_id: Paths.subscription_list_id(list)})
      assert {200, %{subscribed: true}} = query(ctx.conn, [:notifications, :is_subscribed], resource)
    end

    test "returns false when user is not subscribed to goal update", ctx do
      assert {200, res} = query(ctx.conn, [:notifications, :is_subscribed], %{
        resource_id: Paths.goal_update_id(ctx.update1),
        resource_type: "goal_update"
      })

      assert res.subscribed == false
    end

    test "returns true when user is subscribed to goal update", ctx do
      Factory.add_subscription(ctx, :sub1, :update1, person: ctx.person, type: :joined)

      assert {200, res} = query(ctx.conn, [:notifications, :is_subscribed], %{
        resource_id: Paths.goal_update_id(ctx.update1),
        resource_type: "goal_update"
      })

      assert res.subscribed == true
    end

    test "returns false when subscription is canceled", ctx do
      Factory.add_subscription(ctx, :sub1, :update1, person: ctx.person, type: :joined, canceled: true)

      assert {200, res} = query(ctx.conn, [:notifications, :is_subscribed], %{
        resource_id: Paths.goal_update_id(ctx.update1),
        resource_type: "goal_update"
      })

      assert res.subscribed == false
    end

    test "returns false when user is not subscribed to project check-in", ctx do
      assert {200, res} = query(ctx.conn, [:notifications, :is_subscribed], %{
        resource_id: Paths.project_check_in_id(ctx.check_in1),
        resource_type: "project_check_in"
      })

      assert res.subscribed == false
    end

    test "returns true when user is subscribed to project check-in", ctx do
      Factory.add_subscription(ctx, :sub1, :check_in1, person: ctx.person, type: :mentioned)

      assert {200, res} = query(ctx.conn, [:notifications, :is_subscribed], %{
        resource_id: Paths.project_check_in_id(ctx.check_in1),
        resource_type: "project_check_in"
      })

      assert res.subscribed == true
    end

    test "returns false when user is not subscribed to message", ctx do
      assert {200, res} = query(ctx.conn, [:notifications, :is_subscribed], %{
        resource_id: Paths.message_id(ctx.message1),
        resource_type: "message"
      })

      assert res.subscribed == false
    end

    test "returns true when user is subscribed to message", ctx do
      Factory.add_subscription(ctx, :sub1, :message1, person: ctx.person, type: :invited)

      assert {200, res} = query(ctx.conn, [:notifications, :is_subscribed], %{
        resource_id: Paths.message_id(ctx.message1),
        resource_type: "message"
      })

      assert res.subscribed == true
    end

    test "returns true when user is subscribed to a space task", ctx do
      Factory.add_subscription(ctx, :sub1, :space_task1, person: ctx.person, type: :joined)

      assert {200, res} = query(ctx.conn, [:notifications, :is_subscribed], %{
        resource_id: Paths.task_id(ctx.space_task1),
        resource_type: "space_task"
      })

      assert res.subscribed == true
    end

    test "returns true when user is subscribed to a kpi", ctx do
      Factory.add_subscription(ctx, :sub1, :kpi1, person: ctx.person, type: :joined)

      assert {200, res} = query(ctx.conn, [:notifications, :is_subscribed], %{
        resource_id: Paths.kpi_id(ctx.kpi1),
        resource_type: "kpi"
      })

      assert res.subscribed == true
    end

    test "returns 400 for invalid resource type", ctx do
      assert {400, _} = query(ctx.conn, [:notifications, :is_subscribed], %{
        resource_id: Paths.goal_update_id(ctx.update1),
        resource_type: "invalid_type"
      })
    end

    test "returns 404 for non-existent resource", ctx do
      assert {404, _} = query(ctx.conn, [:notifications, :is_subscribed], %{
        resource_id: Paths.goal_update_id(%{id: Ecto.UUID.generate(), inserted_at: DateTime.utc_now()}),
        resource_type: "goal_update"
      })
    end

    test "subscription type doesn't matter, only canceled status", ctx do
      Factory.add_subscription(ctx, :sub1, :update1, person: ctx.person, type: :invited)

      assert {200, res} = query(ctx.conn, [:notifications, :is_subscribed], %{
        resource_id: Paths.goal_update_id(ctx.update1),
        resource_type: "goal_update"
      })

      assert res.subscribed == true
    end

    test "returns true when user is subscribed to project check-in with different subscription type", ctx do
      Factory.add_subscription(ctx, :sub1, :check_in1, person: ctx.person, type: :invited)

      assert {200, res} = query(ctx.conn, [:notifications, :is_subscribed], %{
        resource_id: Paths.project_check_in_id(ctx.check_in1),
        resource_type: "project_check_in"
      })

      assert res.subscribed == true
    end

    test "returns true when user is subscribed to message with different subscription type", ctx do
      Factory.add_subscription(ctx, :sub1, :message1, person: ctx.person, type: :mentioned)

      assert {200, res} = query(ctx.conn, [:notifications, :is_subscribed], %{
        resource_id: Paths.message_id(ctx.message1),
        resource_type: "message"
      })

      assert res.subscribed == true
    end
  end
end
