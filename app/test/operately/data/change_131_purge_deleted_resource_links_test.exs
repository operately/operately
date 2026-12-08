defmodule Operately.Data.Change131PurgeDeletedResourceLinksTest do
  use Operately.DataCase

  alias Operately.ResourceHubs.Node
  alias Operately.Notifications.SubscriptionList
  alias Operately.Search.{Entry, SourceIndexer}

  test "purges a link marked on either row, retaining live siblings and deletion history", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_link(:link, :hub)
      |> Factory.add_link(:node_only, :hub)
      |> Factory.add_link(:live, :hub)
      |> Factory.preload(:link, [:node, :resource_hub])
      |> Factory.add_comment(:reply, :link)
      |> Factory.add_reactions(:reaction, :link)
      |> Factory.add_reactions(:reply_reaction, :reply)

    list = Repo.get!(SubscriptionList, ctx.link.subscription_list_id)
    subscription = Repo.get_by!(Operately.Notifications.Subscription, subscription_list_id: list.id, person_id: ctx.creator.id)
    assert {:ok, _} = SourceIndexer.sync("resource_hub_link", ctx.link.id)
    entry = Repo.get_by!(Entry, source_type: :resource_hub_link, source_id: ctx.link.id)
    activity = Operately.ActivitiesFixtures.activity_fixture(author_id: ctx.creator.id, action: "resource_hub_link_deleted", content: %{link_id: ctx.link.id})
    node = Repo.get!(Node, ctx.node_only.node_id)

    migrate(:down)
    from(l in "resource_links", where: type(l.id, :binary_id) == ^ctx.link.id)
    |> Repo.update_all(set: [deleted_at: DateTime.utc_now()])
    Repo.query!("ALTER TABLE resource_nodes ADD COLUMN IF NOT EXISTS deleted_at timestamp(6)")
    from(n in "resource_nodes", where: type(n.id, :binary_id) == ^node.id)
    |> Repo.update_all(set: [deleted_at: DateTime.utc_now()])
    migrate(:up)

    for record <- [ctx.link, ctx.link.node, ctx.node_only, node, ctx.reply, ctx.reaction, ctx.reply_reaction, subscription, list, entry] do
      refute Repo.reload(record, with_deleted: true)
    end

    assert Repo.reload!(activity).content["link_name"] == ctx.link.name
    assert Repo.reload!(ctx.live)
    assert Repo.get!(Node, ctx.live.node_id)
    assert Repo.get!(SubscriptionList, ctx.live.subscription_list_id)
  end

  defp migrate(direction) do
    module = Operately.Repo.Migrations.RemoveSoftDeletionFromResourceLinks
    unless Code.ensure_loaded?(module), do: Code.require_file("priv/repo/migrations/20261208111024_remove_soft_deletion_from_resource_links.exs")
    Ecto.Migration.Runner.run(Repo, Repo.config(), 20_261_208_111_024, module, :forward, direction, direction, log: false)
  end
end
