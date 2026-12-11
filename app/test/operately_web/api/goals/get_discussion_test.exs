defmodule OperatelyWeb.Api.Goals.GetDiscussionTest do
  use OperatelyWeb.TurboCase

  alias Operately.Access.Binding
  alias Operately.Support.Api.UnpublishedDiscussions

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_space_member(:member, :space)
    |> Factory.add_goal(:goal, :space, space_access: Binding.no_access(), company_access: Binding.no_access())
    |> Factory.add_goal_discussion(:discussion, :goal)
    |> Factory.log_in_person(:creator)
  end

  test "reads the published message by ID using goal access", ctx do
    ctx = Factory.add_reactions(ctx, :reaction, :discussion)
    id = Paths.message_id(ctx.discussion)
    assert {200, %{discussion: result}} = query(ctx.conn, [:goals, :get_discussion], %{id: id})
    assert result.id == id
    assert result.goal.id == Paths.goal_id(ctx.goal)
    assert result.comments_count == 0
    assert result.body == Jason.encode!(ctx.discussion.body)
    assert result.author.id == Paths.person_id(ctx.creator)
    assert [%{person: %{id: reactor}}] = result.reactions
    assert reactor == Paths.person_id(ctx.creator)
    assert result.subscription_list.parent_type == "message"
    assert Enum.any?(result.potential_subscribers, &(&1.person.id == reactor and &1.is_subscribed))
    refute Enum.any?(result.potential_subscribers, &(&1.person.id == Paths.person_id(ctx.member)))

    ctx = Factory.log_in_person(ctx, :member)
    assert {404, _} = query(ctx.conn, [:goals, :get_discussion], %{id: id})
  end

  test "loads only the reader's unread publication and edit notifications", ctx do
    {:ok, _} = Operately.Operations.DiscussionEditing.run(ctx.creator, ctx.discussion, %{title: "Revised discussion"})

    unread_ids =
      for action <- ["goal_discussion_creation", "discussion_editing"] do
        activity = Repo.get_by!(Operately.Activities.Activity, action: action)
        Operately.NotificationsFixtures.notification_fixture(activity_id: activity.id, person_id: ctx.member.id, read: false)
        Operately.NotificationsFixtures.notification_fixture(activity_id: activity.id, person_id: ctx.creator.id, read: false).id
      end

    assert {200, %{discussion: result}} = query(ctx.conn, [:goals, :get_discussion], %{id: Paths.message_id(ctx.discussion)})
    assert Enum.sort(Enum.map(result.notifications, & &1.id)) == Enum.sort(unread_ids)
    refute Enum.any?(result.notifications, & &1.read)
  end

  test "replies belong to the message and inherit goal visibility", ctx do
    id = Paths.message_id(ctx.discussion)
    input = %{entity_id: id, entity_type: "message", content: Jason.encode!(ctx.discussion.body)}
    assert {200, _} = mutation(ctx.conn, [:comments, :create], input)
    assert {200, %{comments: [_]}} = query(ctx.conn, [:comments, :list], Map.delete(input, :content))
    activity = Repo.get_by!(Operately.Activities.Activity, action: "discussion_comment_submitted")
    assert activity.access_context_id == Repo.preload(ctx.goal, :access_context).access_context.id

    ctx = Factory.log_in_person(ctx, :member)
    assert {200, %{comments: []}} = query(ctx.conn, [:comments, :list], Map.delete(input, :content))
  end

  test "get excludes messages owned by another resource", ctx do
    ctx = ctx |> Factory.add_project(:project, :space) |> Factory.add_project_discussion(:project_message, :project)
    assert {404, _} = query(ctx.conn, [:goals, :get_discussion], %{id: Paths.message_id(ctx.project_message)})
  end

  test "get requires authorship and current goal access", ctx do
    ctx = ctx |> Factory.add_space_member(:author, :space) |> UnpublishedDiscussions.setup(:goal_id, ctx.goal)
    UnpublishedDiscussions.assert_get_access(ctx, :goals)
    assert {200, %{children_count: %{discussions_count: 1}}} = query(ctx.conn, [:goals, :count_children], %{id: Paths.goal_id(ctx.goal)})
  end
end
