defmodule Operately.Data.Change124MigratePublishedProjectDiscussionsTest do
  use Operately.DataCase, async: true

  alias Operately.Activities.Activity
  alias Operately.Comments.CommentThread
  alias Operately.Data.Change124MigratePublishedProjectDiscussions, as: Change
  alias Operately.Messages.Message
  alias Operately.Notifications.{Notification, Subscription, SubscriptionList}
  alias Operately.Updates.{Comment, Reaction}
  alias OperatelyWeb.Paths

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_project(:project, :space)
  end

  test "preserves a published discussion, its replies, subscriptions and history across reruns", ctx do
    thread = insert_thread(ctx)
    activity = insert_creation_activity(thread)
    list = Repo.get!(SubscriptionList, thread.subscription_list_id)
    subscriber = Repo.insert!(%Subscription{subscription_list_id: list.id, person_id: ctx.creator.id, type: :invited, canceled: true})
    notification = Repo.insert!(%Notification{activity_id: activity.id, person_id: ctx.creator.id, read: true})
    reply = Repo.insert!(%Comment{entity_type: :comment_thread, entity_id: thread.id, author_id: ctx.creator.id, content: %{"text" => "Reply"}})
    reaction = insert_reaction(ctx, :comment_thread, thread.id)
    reply_reaction = insert_reaction(ctx, :comment, reply.id)
    original_link = "/#{Paths.company_id(ctx.company)}/project-discussions/#{Paths.comment_thread_id(thread)}##{Paths.comment_id(reply)}"
    counts = notification_counts()

    for _run <- 1..2 do
      assert :ok = Change.run()
      assert Repo.get(CommentThread, thread.id) == nil
      message = Repo.get!(Message, thread.id)
      assert message.project_id == ctx.project.id
      assert message.author_id == thread.author_id
      assert message.title == thread.title
      assert message.body == thread.message
      assert message.subscription_list_id == list.id
      assert message.state == :published
      assert message.published_at == DateTime.from_naive!(activity.inserted_at, "Etc/UTC")
      assert {message.inserted_at, message.updated_at} == {thread.inserted_at, thread.updated_at}

      assert Paths.project_discussion_path(ctx.company, message, Repo.reload!(reply)) == original_link
      assert Repo.reload!(reply) == %{reply | entity_type: :message}
      assert Repo.reload!(reaction) == %{reaction | entity_type: :message}
      assert Repo.reload!(reply_reaction) == reply_reaction
      assert Repo.reload!(list) == %{list | parent_type: :message}
      assert Repo.reload!(subscriber) == subscriber
      assert Repo.reload!(activity) == %{activity | comment_thread_id: nil}
      assert Repo.reload!(notification) == notification
      assert notification_counts() == counts
    end

    assert [job] = Repo.all(from j in Oban.Job, where: j.worker == "Operately.Search.IndexUpdates.Worker" and j.args["source_type"] == "discussion")
    assert job.args["source_ids"] == [thread.id]
    assert :ok = Operately.Search.IndexUpdates.Worker.perform(job)
    entry = Repo.get_by!(Operately.Search.Entry, source_type: :discussion, source_id: thread.id)
    assert entry.project_id == ctx.project.id
    assert entry.access_context_id == activity.access_context_id
  end

  test "uses thread creation time for template discussions and leaves activity threads alone", ctx do
    template_thread = insert_thread(ctx)
    other_thread = insert_thread(ctx, :activity)
    other_reaction = insert_reaction(ctx, :comment_thread, other_thread.id)

    assert :ok = Change.run()

    message = Repo.get!(Message, template_thread.id)
    assert message.published_at == DateTime.from_naive!(template_thread.inserted_at, "Etc/UTC")
    assert Repo.get(Message, other_thread.id) == nil
    assert Repo.reload!(other_thread) == other_thread
    assert Repo.reload!(other_reaction) == other_reaction
  end

  test "uses the thread creation date as the title for untitled project discussions", ctx do
    untitled = insert_thread(ctx) |> change(title: nil) |> Repo.update!()
    blank = insert_thread(ctx) |> change(title: " \t\u00A0") |> Repo.update!()

    assert :ok = Change.run()

    message = Repo.get!(Message, untitled.id)
    assert message.title == "2025-01-01"
    assert OperatelyWeb.Paths.message_id(message) == OperatelyWeb.Paths.comment_thread_id(untitled)
    assert Repo.get!(Message, blank.id).title == "2025-01-01"
    assert OperatelyWeb.Api.Types.Id.decode(OperatelyWeb.Paths.comment_thread_id(blank)) == {:ok, blank.id}
  end

  test "skips threads without a project ID and migrates threads with a project", ctx do
    unowned = insert_thread(ctx) |> change(parent_id: nil) |> Repo.update!()
    owned = insert_thread(ctx)

    assert :ok = Change.run()
    assert Repo.reload!(unowned) == unowned
    refute Repo.get(Message, unowned.id)
    assert Repo.get!(Message, owned.id).project_id == ctx.project.id
  end

  test "a deleted space's orphaned threads do not block other projects", ctx do
    orphan = insert_thread(ctx)
    assert {:ok, _} = Operately.Operations.SpaceDeleting.run(Repo.preload(ctx.space, :company))
    refute Repo.get(Operately.Projects.Project, ctx.project.id)

    other = ctx |> Factory.add_space(:other_space) |> Factory.add_project(:project, :other_space)
    surviving = insert_thread(other)

    assert :ok = Change.run()
    assert Repo.get!(Message, surviving.id).project_id == other.project.id
    assert Repo.reload!(orphan) == orphan
    assert Repo.get(Message, orphan.id) == nil
  end

  test "rejects a conflicting message UUID without changing the source", ctx do
    thread = insert_thread(ctx)
    existing = Repo.insert!(%Message{id: thread.id, project_id: ctx.project.id, title: "Existing", state: :draft})

    assert_raise RuntimeError, ~r/message.*already exists/i, fn -> Change.run() end
    assert Repo.reload!(thread) == thread
    assert Repo.reload!(existing) == existing
  end

  test "rejects two creation events for one thread", ctx do
    thread = insert_thread(ctx)
    insert_creation_activity(thread)
    insert_creation_activity(thread)

    assert_raise RuntimeError, ~r/creation activit/i, fn -> Change.run() end
    assert Repo.reload!(thread) == thread
  end

  test "rolls back copied messages and moved replies if a subscription list belongs elsewhere", ctx do
    thread = insert_thread(ctx)
    reply = Repo.insert!(%Comment{entity_type: :comment_thread, entity_id: thread.id, author_id: ctx.creator.id, content: %{"text" => "Reply"}})
    list = Repo.get!(SubscriptionList, thread.subscription_list_id)
    list |> change(parent_id: Ecto.UUID.generate()) |> Repo.update!()

    assert_raise RuntimeError, ~r/discussion-owned subscription lists/, fn -> Change.run() end

    assert Repo.get(Message, thread.id) == nil
    assert Repo.reload!(thread) == thread
    assert Repo.reload!(reply) == reply
  end

  # Insert the legacy storage directly so these fixtures still work after the API switches to messages.
  defp insert_thread(ctx, parent_type \\ :project) do
    id = Ecto.UUID.generate()
    list = Repo.insert!(%SubscriptionList{parent_type: :comment_thread, parent_id: id, send_to_everyone: true})

    Repo.insert!(%CommentThread{
      id: id,
      parent_type: parent_type,
      parent_id: ctx.project.id,
      author_id: ctx.creator.id,
      subscription_list_id: list.id,
      title: "Release plan",
      message: %{"type" => "doc", "content" => []},
      has_title: true,
      inserted_at: ~N[2025-01-01 12:00:00],
      updated_at: ~N[2025-01-05 12:00:00]
    })
  end

  defp insert_creation_activity(thread) do
    Repo.insert!(%Activity{
      action: "project_discussion_submitted",
      author_id: thread.author_id,
      access_context_id: Repo.get_by!(Operately.Access.Context, project_id: thread.parent_id).id,
      comment_thread_id: thread.id,
      content: %{"discussion_id" => thread.id, "project_id" => thread.parent_id},
      inserted_at: ~N[2025-01-01 12:01:00]
    })
  end

  defp notification_counts do
    email_jobs = from j in Oban.Job, where: j.worker in ["Operately.Notifications.EmailWorker", "Operately.Notifications.BufferedEmailWorker"]
    {Repo.aggregate(Activity, :count), Repo.aggregate(Notification, :count), Repo.aggregate(email_jobs, :count)}
  end

  defp insert_reaction(ctx, entity_type, entity_id) do
    Repo.insert!(%Reaction{entity_type: entity_type, entity_id: entity_id, person_id: ctx.creator.id, emoji: "👍"})
  end
end
