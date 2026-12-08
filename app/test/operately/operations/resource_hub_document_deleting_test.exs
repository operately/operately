defmodule Operately.Operations.ResourceHubDocumentDeletingTest do
  use Operately.DataCase
  use Operately.Support.Notifications

  alias Operately.Activities.{Activity, NotificationDispatcher}
  alias Operately.Notifications.{Subscription, SubscriptionList}
  alias Operately.Operations.{InlineThreadReplying, ResourceHubDocumentDeleting}
  alias Operately.ResourceHubs.DocumentVersion
  alias Operately.Search.{Entry, SourceIndexer}
  alias Operately.Support.RichText

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_space_member(:subscriber, :space)
    |> Factory.add_resource_hub(:hub, :space, :creator)
    |> Factory.add_document(:document, :hub, content: RichText.rich_text("Hello world"))
    |> Factory.preload(:document, [:node, :resource_hub])
  end

  test "records the document name without notifying subscribers", ctx do
    list = Repo.get!(SubscriptionList, ctx.document.subscription_list_id)
    {:ok, _} = Operately.Notifications.update_subscription_list(list, %{send_to_everyone: true})

    Oban.Testing.with_testing_mode(:manual, fn ->
      assert {:ok, _} = ResourceHubDocumentDeleting.run(ctx.creator, ctx.document)
      activity = Repo.one!(from a in Activity, where: a.action == "resource_hub_document_deleted" and a.content["document_id"] == ^ctx.document.id)
      assert activity.content["document_name"] == ctx.document.name
      assert [] == Oban.Testing.all_enqueued(Repo, worker: NotificationDispatcher, args: %{activity_id: activity.id})

      dispatch_activity_notifications(activity.id)
      assert fetch_notifications(activity.id) == []
    end)
  end

  test "permanently deletes the document and its owned records", ctx do
    ctx =
      ctx
      |> Factory.add_comment(:comment, :document)
      |> Factory.add_inline_thread(:thread, :document, from: 1, to: 6, quote: "Hello")
      |> Factory.add_reactions(:reaction, :document)
      |> Factory.add_reactions(:comment_reaction, :comment)

    assert {:ok, thread} = InlineThreadReplying.run(ctx.subscriber, ctx.thread, RichText.rich_text("A reply"))
    [opening, reply] = thread.messages
    ctx = ctx |> Map.put(:reply, reply) |> Factory.add_reactions(:reply_reaction, :reply)

    document = ctx.document
    list = Repo.get!(SubscriptionList, document.subscription_list_id)
    subscription = Repo.get_by!(Subscription, subscription_list_id: list.id, person_id: ctx.creator.id)
    version = Repo.get_by!(DocumentVersion, document_id: document.id, version_number: 1)
    assert {:ok, _} = SourceIndexer.sync("resource_hub_document", document.id)
    entry = Repo.get_by!(Entry, source_type: :resource_hub_document, source_id: document.id)

    assert {:ok, _} = ResourceHubDocumentDeleting.run(ctx.creator, document)

    for record <- [document, document.node, list, subscription, version, entry, ctx.comment, ctx.reaction, ctx.comment_reaction, thread, opening, reply, ctx.reply_reaction] do
      refute Repo.reload(record, with_deleted: true)
    end

    assert {:error, :not_found} = InlineThreadReplying.run(ctx.subscriber, thread, RichText.rich_text("Late reply"))
    assert {:error, :not_found} = Operately.Operations.CommentAdding.run(ctx.creator, document, :resource_hub_document, ctx.comment.content)
    assert {:error, :not_found} = Operately.Operations.ReactionAdding.run(ctx.creator, document.id, :resource_hub_document, "👍")
    assert {:error, :not_found} = ResourceHubDocumentDeleting.run(ctx.creator, document)
  end
end
