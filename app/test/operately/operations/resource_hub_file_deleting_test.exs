defmodule Operately.Operations.ResourceHubFileDeletingTest do
  use Operately.DataCase
  use Operately.Support.Notifications

  alias Operately.Activities.Activity
  alias Operately.Activities.NotificationDispatcher

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_space_member(:subscriber, :space)
    |> Factory.add_resource_hub(:hub, :space, :creator)
    |> Factory.add_file(:upload, :hub)
    |> Factory.preload(:upload, [:node, :resource_hub])
  end

  test "records deletion without notifying subscribers", ctx do
    list = Repo.get!(Operately.Notifications.SubscriptionList, ctx.upload.subscription_list_id)
    {:ok, _} = Operately.Notifications.update_subscription_list(list, %{send_to_everyone: true})

    Oban.Testing.with_testing_mode(:manual, fn ->
      assert {:ok, _} = Operately.Operations.ResourceHubFileDeleting.run(ctx.creator, ctx.upload)
      activity = Repo.one!(from a in Activity, where: a.action == "resource_hub_file_deleted" and a.content["file_id"] == ^ctx.upload.id)
      assert activity.content["file_name"] == ctx.upload.name
      assert [] == Oban.Testing.all_enqueued(Operately.Repo, worker: NotificationDispatcher, args: %{activity_id: activity.id})

      # A dispatcher job queued before the upgrade can still run.
      dispatch_activity_notifications(activity.id)
      assert fetch_notifications(activity.id) == []
    end)
  end

  test "deletes the file's children and rejects writes to the removed file", ctx do
    ctx =
      ctx
      |> Factory.add_comment(:comment, :upload)
      |> Factory.add_reactions(:reaction, :upload)
      |> Factory.add_reactions(:comment_reaction, :comment)

    list = Repo.get!(Operately.Notifications.SubscriptionList, ctx.upload.subscription_list_id)
    blob = Repo.get!(Operately.Blobs.Blob, ctx.upload.blob_id)
    subscription = Repo.get_by!(Operately.Notifications.Subscription, subscription_list_id: list.id, person_id: ctx.creator.id)
    assert {:ok, _} = Operately.Search.SourceIndexer.sync("resource_hub_file", ctx.upload.id)
    entry = Repo.get_by!(Operately.Search.Entry, source_type: :resource_hub_file, source_id: ctx.upload.id)

    assert {:ok, _} = Operately.Operations.ResourceHubFileDeleting.run(ctx.creator, ctx.upload)
    for record <- [ctx.upload, ctx.upload.node, ctx.comment, ctx.reaction, ctx.comment_reaction, list, subscription, entry], do: refute(Repo.reload(record, with_deleted: true))

    assert Repo.reload!(blob)

    assert {:error, :not_found} = Operately.Operations.ResourceHubParentFolderEditing.run(ctx.creator, ctx.upload, ctx.upload.node.parent_folder_id)
    assert {:error, :not_found} = Operately.Operations.CommentAdding.run(ctx.creator, ctx.upload, :resource_hub_file, ctx.comment.content)
    assert {:error, :not_found} = Operately.Operations.ReactionAdding.run(ctx.creator, ctx.upload.id, :resource_hub_file, "👍")
    assert {:error, :not_found} = Operately.Operations.ResourceHubFileEditing.run(ctx.creator, ctx.upload, %{name: ctx.upload.name, description: ctx.upload.description})
    assert {:error, :not_found} = Operately.Operations.ResourceHubFileDeleting.run(ctx.creator, ctx.upload)
  end
end
