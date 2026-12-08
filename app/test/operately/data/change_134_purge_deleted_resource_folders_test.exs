defmodule Operately.Data.Change134PurgeDeletedResourceFoldersTest do
  use Operately.DataCase

  alias Operately.ActivitiesFixtures
  alias Operately.Notifications.SubscriptionList
  alias Operately.Search.{Entry, SourceIndexer}
  alias Operately.Support.RichText

  test "purges legacy trees marked on either row and preserves the deletion history", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_folder(:folder, :hub)
      |> Factory.add_folder(:nested, :hub, :folder)
      |> Factory.add_folder(:marked_node, :hub)
      |> Factory.add_document(:document, :hub, folder: :nested, content: RichText.rich_text("Hello world"))
      |> Factory.add_file(:file, :hub, folder: :marked_node)
      |> Factory.add_link(:link, :hub, folder: :nested)
      |> Factory.add_document(:live, :hub)
      |> Factory.preload(:document, [:node, :resource_hub])
      |> Factory.add_comment(:comment, :document)
      |> Factory.add_inline_thread(:thread, :document, from: 1, to: 6, quote: "Hello")
      |> Factory.add_reactions(:reaction, :document)

    [message] = ctx.thread.messages
    list = Repo.get!(SubscriptionList, ctx.document.subscription_list_id)
    assert {:ok, _} = SourceIndexer.sync("resource_hub_document", ctx.document.id)
    entry = Repo.get_by!(Entry, source_type: :resource_hub_document, source_id: ctx.document.id)
    activity = ActivitiesFixtures.activity_fixture(author_id: ctx.creator.id, action: "resource_hub_folder_deleted", content: %{folder_id: ctx.folder.id})

    migrate(:down)
    mark_deleted("resource_folders", ctx.folder.id)
    mark_deleted("resource_nodes", ctx.marked_node.node_id)
    migrate(:up)

    for record <- [ctx.folder, ctx.nested, ctx.marked_node, ctx.document, ctx.file, ctx.link, ctx.comment, ctx.thread, message, ctx.reaction, list, entry] do
      refute Repo.reload(record)
    end

    assert Repo.reload!(activity).content["folder_name"] == ctx.folder.name
    assert Repo.reload!(ctx.live)
  end

  defp mark_deleted(table, id) do
    from(record in table, where: type(record.id, :binary_id) == ^id)
    |> Repo.update_all(set: [deleted_at: DateTime.utc_now()])
  end

  defp migrate(direction) do
    module = Operately.Repo.Migrations.RemoveSoftDeletionFromResourceFolders
    unless Code.ensure_loaded?(module), do: Code.require_file("priv/repo/migrations/20261208184817_remove_soft_deletion_from_resource_folders.exs")
    Ecto.Migration.Runner.run(Repo, Repo.config(), 20_261_208_184_817, module, :forward, direction, direction, log: false)
  end
end
