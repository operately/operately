defmodule Operately.Operations.DiscussionEditingTest do
  use Operately.DataCase
  use Operately.Support.Notifications

  alias Operately.Access.Binding
  alias Operately.Activities.Activity
  alias Operately.Notifications.Subscription
  alias Operately.Operations.{DiscussionEditing, DiscussionPosting}
  alias Operately.Support.RichText

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_space_member(:subscriber, :space)
    |> Factory.add_space_member(:mentioned, :space)
    |> Factory.add_space_member(:other, :space)
  end

  test "all subscribers includes new mentions and skips members who opted out", ctx do
    message = post(ctx, ctx.space, send_to_everyone: true)
    assert {:ok, _} = Operately.Notifications.create_subscription(%{
      subscription_list_id: message.subscription_list_id,
      person_id: ctx.other.id,
      type: :joined,
      canceled: true
    })

    body = RichText.rich_text(mentioned_people: [ctx.mentioned]) |> Jason.decode!()
    activity = edit(ctx, message, %{body: body, edit_notification_recipients: :all_subscribers})

    assert recipients(activity) == MapSet.new([ctx.subscriber.id, ctx.mentioned.id])
    assert Repo.get_by!(Subscription, subscription_list_id: message.subscription_list_id, person_id: ctx.mentioned.id).type == :mentioned
  end

  test "selected project recipients are scoped to the edit and current project access", ctx do
    ctx =
      ctx
      |> Factory.add_project(:project, :space, company_access_level: Binding.no_access(), space_access_level: Binding.no_access())
      |> Factory.add_project_contributor(:selected, :project, :as_person)
      |> Factory.add_project_contributor(:unselected, :project, :as_person)

    message = post(ctx, ctx.project, subscriber_ids: [ctx.selected.id, ctx.unselected.id, ctx.other.id])
    subscriptions = subscriptions(message)

    activity = edit(ctx, message, %{edit_notification_recipients: [ctx.selected.id, ctx.other.id, ctx.creator.id]})

    assert activity.access_context_id == Repo.preload(ctx.project, :access_context).access_context.id
    assert recipients(activity) == MapSet.new([ctx.selected.id])
    assert subscriptions(message) == subscriptions
  end

  test "a silent goal edit still subscribes people mentioned in it", ctx do
    ctx = Factory.add_goal(ctx, :goal, :space, champion: :mentioned)
    message = post(ctx, ctx.goal, subscriber_ids: [ctx.subscriber.id])
    body = RichText.rich_text(mentioned_people: [ctx.mentioned]) |> Jason.decode!()
    activity = edit(ctx, message, %{body: body, edit_notification_recipients: []})

    assert activity.content["goal_id"] == ctx.goal.id
    assert activity.access_context_id == Repo.preload(ctx.goal, :access_context).access_context.id
    assert recipients(activity) == MapSet.new()
    assert subscriptions(message) == %{ctx.creator.id => false, ctx.subscriber.id => false, ctx.mentioned.id => false}
  end

  defp post(ctx, owner, opts) do
    attrs = %{title: "Release discussion", content: RichText.rich_text("Initial text"), subscriber_ids: [], send_to_everyone: false}
    {:ok, message} = DiscussionPosting.run(ctx.creator, owner, Map.merge(attrs, Map.new(opts)))
    message
  end

  defp edit(ctx, message, attrs) do
    assert {:ok, _} =
             Oban.Testing.with_testing_mode(:manual, fn ->
               DiscussionEditing.run(ctx.creator, message, Map.put(attrs, :title, "Edited release discussion"))
             end)

    Repo.one!(
      from a in Activity,
        where: a.action == "discussion_editing" and a.content["discussion_id"] == ^message.id
    )
  end

  defp recipients(activity) do
    dispatch_activity_notifications(activity.id)
    MapSet.new(fetch_notifications(activity.id), & &1.person_id)
  end

  defp subscriptions(message) do
    Repo.all(from s in Subscription, where: s.subscription_list_id == ^message.subscription_list_id)
    |> Map.new(&{&1.person_id, &1.canceled})
  end
end
