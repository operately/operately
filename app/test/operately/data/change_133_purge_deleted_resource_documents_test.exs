defmodule Operately.Data.Change133PurgeDeletedResourceDocumentsTest do
  use Operately.DataCase

  alias Operately.Activities.Activity
  alias Operately.Notifications.SubscriptionList
  alias Operately.ResourceHubs.{DocumentVersion, Node}
  alias Operately.Search.{Entry, SourceIndexer}
  alias Operately.Support.RichText

  setup do
    Repo.query!("ALTER TABLE resource_nodes ADD COLUMN IF NOT EXISTS deleted_at timestamp(6)")
    :ok
  end

  test "backfills the node ID on older document comment activities", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_document(:document, :hub)
      |> Factory.preload(:document, [:node, :resource_hub])
      |> Factory.add_comment(:comment, :document)

    activity = Repo.get_by!(Activity, action: "resource_hub_document_commented", author_id: ctx.creator.id)
    legacy_content = Map.delete(activity.content, "node_id")
    activity |> Ecto.Changeset.change(content: legacy_content) |> Repo.update!()

    migrate(:down)
    migrate(:up)

    assert Repo.reload!(activity).content == activity.content
  end

  test "purges documents marked on either row and preserves deletion history and live siblings", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_document(:document, :hub, content: RichText.rich_text("Hello world"))
      |> Factory.add_document(:node_only, :hub)
      |> Factory.add_document(:live, :hub)
      |> Factory.preload(:document, [:node, :resource_hub])
      |> Factory.add_comment(:comment, :document)
      |> Factory.add_reactions(:reaction, :document)
      |> Factory.add_inline_thread(:thread, :document, from: 1, to: 6, quote: "Hello")
      |> Factory.add_inline_thread(:live_thread, :live, from: 1, to: 8, quote: "Content")

    [message] = ctx.thread.messages
    ctx = ctx |> Map.put(:message, message) |> Factory.add_reactions(:message_reaction, :message)
    list = Repo.get!(SubscriptionList, ctx.document.subscription_list_id)
    version = Repo.get_by!(DocumentVersion, document_id: ctx.document.id, version_number: 1)
    assert {:ok, _} = SourceIndexer.sync("resource_hub_document", ctx.document.id)
    entry = Repo.get_by!(Entry, source_type: :resource_hub_document, source_id: ctx.document.id)
    activity = Operately.ActivitiesFixtures.activity_fixture(author_id: ctx.creator.id, action: "resource_hub_document_deleted", content: %{document_id: ctx.document.id})
    node = Repo.get!(Node, ctx.node_only.node_id)

    migrate(:down)
    from(d in "resource_documents", where: type(d.id, :binary_id) == ^ctx.document.id) |> Repo.update_all(set: [deleted_at: DateTime.utc_now()])
    from(n in "resource_nodes", where: type(n.id, :binary_id) == ^node.id)
    |> Repo.update_all(set: [deleted_at: DateTime.utc_now()])
    migrate(:up)

    for record <- [ctx.document, ctx.document.node, ctx.node_only, node, ctx.comment, ctx.reaction, ctx.thread, message, ctx.message_reaction, list, version, entry] do
      refute Repo.reload(record, with_deleted: true)
    end

    assert Repo.reload!(activity).content["document_name"] == ctx.document.name
    assert Repo.reload!(ctx.live)
    assert Repo.reload!(ctx.live_thread)
    assert Repo.get!(Node, ctx.live.node_id)
    assert Repo.get!(SubscriptionList, ctx.live.subscription_list_id)
  end

  defp migrate(direction) do
    module = Operately.Repo.Migrations.RemoveSoftDeletionFromResourceDocuments
    unless Code.ensure_loaded?(module), do: Code.require_file("priv/repo/migrations/20261208172554_remove_soft_deletion_from_resource_documents.exs")
    Ecto.Migration.Runner.run(Repo, Repo.config(), 20_261_208_172_554, module, :forward, direction, direction, log: false)
  end
end
