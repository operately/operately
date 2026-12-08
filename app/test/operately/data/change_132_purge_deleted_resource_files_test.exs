defmodule Operately.Data.Change132PurgeDeletedResourceFilesTest do
  use Operately.DataCase

  alias Operately.ResourceHubs.Node
  alias Operately.Notifications.SubscriptionList
  alias Operately.Search.{Entry, SourceIndexer}

  test "purges a file marked on either row, retaining live siblings and deletion history", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_file(:file, :hub)
      |> Factory.add_file(:node_only, :hub)
      |> Factory.add_file(:live, :hub)
      |> Factory.preload(:file, [:node, :resource_hub])
      |> Factory.add_comment(:reply, :file)
      |> Factory.add_reactions(:reaction, :file)
      |> Factory.add_reactions(:reply_reaction, :reply)

    list = Repo.get!(SubscriptionList, ctx.file.subscription_list_id)
    subscription = Repo.get_by!(Operately.Notifications.Subscription, subscription_list_id: list.id, person_id: ctx.creator.id)
    assert {:ok, _} = SourceIndexer.sync("resource_hub_file", ctx.file.id)
    entry = Repo.get_by!(Entry, source_type: :resource_hub_file, source_id: ctx.file.id)
    activity = Operately.ActivitiesFixtures.activity_fixture(author_id: ctx.creator.id, action: "resource_hub_file_deleted", content: %{file_id: ctx.file.id})
    node = Repo.get!(Node, ctx.node_only.node_id)

    migrate(:down)
    from(f in "resource_files", where: type(f.id, :binary_id) == ^ctx.file.id)
    |> Repo.update_all(set: [deleted_at: DateTime.utc_now()])
    Repo.query!("ALTER TABLE resource_nodes ADD COLUMN IF NOT EXISTS deleted_at timestamp(6)")
    from(n in "resource_nodes", where: type(n.id, :binary_id) == ^node.id)
    |> Repo.update_all(set: [deleted_at: DateTime.utc_now()])
    migrate(:up)

    for record <- [ctx.file, ctx.file.node, ctx.node_only, node, ctx.reply, ctx.reaction, ctx.reply_reaction, subscription, list, entry] do
      refute Repo.reload(record, with_deleted: true)
    end

    assert Repo.reload!(activity).content["file_name"] == ctx.file.name
    assert Repo.reload!(ctx.live)
    assert Repo.get!(Node, ctx.live.node_id)
    assert Repo.get!(SubscriptionList, ctx.live.subscription_list_id)
  end

  defp migrate(direction) do
    module = Operately.Repo.Migrations.RemoveSoftDeletionFromResourceFiles
    unless Code.ensure_loaded?(module), do: Code.require_file("priv/repo/migrations/20261208134351_remove_soft_deletion_from_resource_files.exs")
    Ecto.Migration.Runner.run(Repo, Repo.config(), 20_261_208_134_351, module, :forward, direction, direction, log: false)
  end
end
