defmodule Operately.Operations.ResourceHubLinkDeletingTest do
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
    |> Factory.add_link(:link, :hub)
    |> Factory.preload(:link, [:node, :resource_hub])
  end

  test "records deletion without notifying subscribers", ctx do
    list = Repo.get!(Operately.Notifications.SubscriptionList, ctx.link.subscription_list_id)
    {:ok, _} = Operately.Notifications.update_subscription_list(list, %{send_to_everyone: true})

    Oban.Testing.with_testing_mode(:manual, fn ->
      assert {:ok, _} = Operately.Operations.ResourceHubLinkDeleting.run(ctx.creator, ctx.link)
      activity = Repo.one!(from a in Activity, where: a.action == "resource_hub_link_deleted" and a.content["link_id"] == ^ctx.link.id)
      assert activity.content["link_name"] == ctx.link.name
      assert [] == Oban.Testing.all_enqueued(Operately.Repo, worker: NotificationDispatcher, args: %{activity_id: activity.id})

      # A dispatcher job queued before the upgrade can still run.
      dispatch_activity_notifications(activity.id)
      assert fetch_notifications(activity.id) == []
    end)
  end

  test "deletes the link's children and rejects writes to the removed link", ctx do
    ctx =
      ctx
      |> Factory.add_comment(:comment, :link)
      |> Factory.add_reactions(:reaction, :link)
      |> Factory.add_reactions(:comment_reaction, :comment)

    list = Repo.get!(Operately.Notifications.SubscriptionList, ctx.link.subscription_list_id)
    assert {:ok, _} = Operately.Search.SourceIndexer.sync("resource_hub_link", ctx.link.id)
    entry = Repo.get_by!(Operately.Search.Entry, source_type: :resource_hub_link, source_id: ctx.link.id)

    assert {:ok, _} = Operately.Operations.ResourceHubLinkDeleting.run(ctx.creator, ctx.link)
    for record <- [ctx.link, ctx.link.node, ctx.comment, ctx.reaction, ctx.comment_reaction, list, entry], do: refute(Repo.reload(record, with_deleted: true))

    assert {:error, :not_found} = Operately.Operations.ResourceHubParentFolderEditing.run(ctx.creator, ctx.link, ctx.link.node.parent_folder_id)
    assert {:error, :not_found} = Operately.Operations.CommentAdding.run(ctx.creator, ctx.link, :resource_hub_link, ctx.comment.content)
    assert {:error, :not_found} = Operately.Operations.ReactionAdding.run(ctx.creator, ctx.link.id, :resource_hub_link, "👍")
    assert {:error, :not_found} = Operately.Operations.ResourceHubLinkDeleting.run(ctx.creator, ctx.link)
  end
end
