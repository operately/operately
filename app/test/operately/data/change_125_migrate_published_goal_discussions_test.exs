defmodule Operately.Data.Change125MigratePublishedGoalDiscussionsTest do
  use Operately.DataCase, async: true

  alias Operately.Activities.Activity
  alias Operately.Comments.CommentThread
  alias Operately.Data.Change125MigratePublishedGoalDiscussions, as: Change
  alias Operately.Messages.Message
  alias Operately.Notifications.{Notification, Subscription, SubscriptionList}
  alias Operately.Updates.{Comment, Reaction}

  setup ctx do
    ctx |> Factory.setup() |> Factory.add_space(:space) |> Factory.add_goal(:goal, :space)
  end

  test "moves an edited discussion and preserves its activity, replies and subscribers across reruns", ctx do
    {activity, thread, list} = insert_activity_thread(ctx, "goal_discussion_creation")
    edit = Repo.insert!(%Activity{action: "goal_discussion_editing", author_id: ctx.creator.id, content: %{"activity_id" => activity.id, "goal_id" => ctx.goal.id}})
    notification = Repo.insert!(%Notification{activity_id: activity.id, person_id: ctx.creator.id, read: true})
    subscriber = Repo.insert!(%Subscription{subscription_list_id: list.id, person_id: ctx.creator.id, type: :invited, canceled: true})
    reply = Repo.insert!(%Comment{entity_type: :comment_thread, entity_id: thread.id, author_id: ctx.creator.id, content: %{"text" => "Reply"}})
    reaction = insert_reaction(ctx, :comment_thread, thread.id)
    reply_reaction = insert_reaction(ctx, :comment, reply.id)
    {closing, retrospective, other_list} = insert_activity_thread(ctx, "goal_closing")
    other_reaction = insert_reaction(ctx, :comment_thread, retrospective.id)
    counts = event_counts()

    for _run <- 1..2 do
      assert :ok = Change.run()

      message = Repo.get!(Message, thread.id)
      assert {message.goal_id, message.author_id} == {ctx.goal.id, activity.author_id}
      assert {message.title, message.body} == {thread.title, thread.message}
      assert message.subscription_list_id == list.id
      assert message.state == :published
      assert message.published_at == DateTime.from_naive!(activity.inserted_at, "Etc/UTC")
      assert {message.inserted_at, message.updated_at} == {thread.inserted_at, thread.updated_at}
      refute Repo.get(CommentThread, thread.id)

      assert Repo.reload!(activity) == %{activity | comment_thread_id: nil, content: Map.put(activity.content, "discussion_id", thread.id)}
      assert Repo.reload!(edit) == %{edit | content: %{"discussion_id" => thread.id, "goal_id" => ctx.goal.id}}
      assert Repo.reload!(notification) == notification
      assert Repo.reload!(reply) == %{reply | entity_type: :message}
      assert Repo.reload!(reaction) == %{reaction | entity_type: :message}
      assert Repo.reload!(reply_reaction) == reply_reaction
      assert Repo.reload!(list) == %{list | parent_type: :message}
      assert Repo.reload!(subscriber) == subscriber
      assert event_counts() == counts

      assert Repo.reload!(closing) == closing
      assert Repo.reload!(retrospective) == retrospective
      assert Repo.reload!(other_list) == other_list
      assert Repo.reload!(other_reaction) == other_reaction
      refute Repo.get(Message, retrospective.id)
    end

    assert [job] = Repo.all(from j in Oban.Job, where: j.worker == "Operately.Search.IndexUpdates.Worker" and j.args["source_type"] == "discussion")
    assert job.args["source_ids"] == [thread.id]
    assert :ok = Operately.Search.IndexUpdates.Worker.perform(job)
    entry = Repo.get_by!(Operately.Search.Entry, source_type: :discussion, source_id: thread.id)
    assert entry.goal_id == ctx.goal.id
  end

  test "rejects a UUID already used by a message", ctx do
    {activity, thread, _list} = insert_activity_thread(ctx, "goal_discussion_creation")
    existing = Repo.insert!(%Message{id: thread.id, goal_id: ctx.goal.id, state: :draft, title: "Existing"})

    assert_raise RuntimeError, ~r/message.*already exists/, fn -> Change.run() end
    assert Repo.reload!(existing) == existing
    assert Repo.reload!(activity) == activity
    assert Repo.reload!(thread) == thread
  end

  test "uses the thread date for a blank legacy title", ctx do
    {_activity, thread, _list} = insert_activity_thread(ctx, "goal_discussion_creation")
    thread |> change(title: " \t") |> Repo.update!()

    assert :ok = Change.run()
    assert Repo.get!(Message, thread.id).title == "2025-02-01"
  end

  test "rejects an existing discussion ID claimed by another creation event", ctx do
    {activity, thread, _list} = insert_activity_thread(ctx, "goal_discussion_creation")
    Repo.insert!(%Activity{action: activity.action, content: Map.put(activity.content, "discussion_id", thread.id)})

    assert_raise RuntimeError, ~r/another creation activity/, fn -> Change.run() end
    assert Repo.reload!(activity) == activity
    assert Repo.reload!(thread) == thread
  end

  test "rejects a second activity referencing the thread before a cascading delete", ctx do
    {activity, thread, _list} = insert_activity_thread(ctx, "goal_discussion_creation")
    other = Repo.insert!(%Activity{action: "goal_closing", comment_thread_id: thread.id})

    assert_raise RuntimeError, ~r/activity/, fn -> Change.run() end
    assert Repo.reload!(other) == other
    assert Repo.reload!(activity) == activity
    assert Repo.reload!(thread) == thread
  end

  test "rolls back the copied message and its replies when the subscription list belongs elsewhere", ctx do
    {activity, thread, list} = insert_activity_thread(ctx, "goal_discussion_creation")
    list |> change(parent_id: Ecto.UUID.generate()) |> Repo.update!()
    reply = Repo.insert!(%Comment{entity_type: :comment_thread, entity_id: thread.id, author_id: ctx.creator.id})

    assert_raise RuntimeError, ~r/subscription list/, fn -> Change.run() end
    refute Repo.get(Message, thread.id)
    assert Repo.reload!(activity) == activity
    assert Repo.reload!(thread) == thread
    assert Repo.reload!(reply) == reply
  end

  # Build the legacy rows directly so the fixtures survive the writer switch.
  defp insert_activity_thread(ctx, action) do
    thread_id = Ecto.UUID.generate()
    list = Repo.insert!(%SubscriptionList{parent_type: :comment_thread, parent_id: thread_id, send_to_everyone: true})

    activity =
      Repo.insert!(%Activity{
        action: action,
        author_id: ctx.creator.id,
        access_context_id: Repo.get_by!(Operately.Access.Context, goal_id: ctx.goal.id).id,
        content: %{"goal_id" => ctx.goal.id, "space_id" => ctx.space.id, "company_id" => ctx.company.id},
        inserted_at: ~N[2025-02-01 10:00:00]
      })

    thread =
      Repo.insert!(%CommentThread{
        id: thread_id,
        parent_type: :activity,
        parent_id: activity.id,
        subscription_list_id: list.id,
        title: "Edited title",
        has_title: true,
        message: %{"type" => "doc", "content" => []},
        inserted_at: ~N[2025-02-01 10:00:01],
        updated_at: ~N[2025-02-02 12:00:00]
      })

    {activity |> change(comment_thread_id: thread.id) |> Repo.update!(), thread, list}
  end

  defp insert_reaction(ctx, entity_type, entity_id) do
    Repo.insert!(%Reaction{entity_type: entity_type, entity_id: entity_id, person_id: ctx.creator.id, emoji: "👍"})
  end

  defp event_counts do
    email_jobs = from j in Oban.Job, where: j.worker in ["Operately.Notifications.EmailWorker", "Operately.Notifications.BufferedEmailWorker"]
    {Repo.aggregate(Activity, :count), Repo.aggregate(Notification, :count), Repo.aggregate(email_jobs, :count)}
  end
end
