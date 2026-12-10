defmodule Operately.Operations.ResourceHubLinkDeletingTest do
  use Operately.DataCase

  alias Operately.Activities.Activity

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_space_member(:subscriber, :space)
    |> Factory.add_resource_hub(:hub, :space, :creator)
    |> Factory.add_link(:link, :hub)
    |> Factory.preload(:link, [:node, :resource_hub])
  end

  test "deletes the link's activities", ctx do
    activity = Operately.ActivitiesFixtures.activity_fixture(
      author_id: ctx.creator.id,
      action: "resource_hub_link_created",
      content: %{"node_id" => ctx.link.node_id}
    )

    assert {:ok, _} = Operately.Operations.ResourceHubLinkDeleting.run(ctx.creator, ctx.link)
    refute Repo.reload(activity)
    refute Repo.exists?(from a in Activity, where: a.action == "resource_hub_link_deleted" and a.content["node_id"] == ^ctx.link.node_id)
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
