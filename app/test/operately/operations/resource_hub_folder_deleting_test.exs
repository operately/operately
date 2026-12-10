defmodule Operately.Operations.ResourceHubFolderDeletingTest do
  use Operately.DataCase

  alias Ecto.Adapters.SQL.Sandbox
  alias Operately.Activities.Activity
  alias Operately.Notifications.SubscriptionList
  alias Operately.Operations.{InlineThreadCreating, ResourceHubFolderCreating, ResourceHubFolderDeleting, ResourceHubLinkDeleting}
  alias Operately.Repo.Locking
  alias Operately.Search.{Entry, SourceIndexer}
  alias Operately.Support.RichText

  test "permanently deletes the complete folder tree and its activities", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_folder(:folder, :hub)
      |> Factory.add_folder(:nested, :hub, :folder)
      |> Factory.add_document(:document, :hub, folder: :nested, content: RichText.rich_text("Hello world"))
      |> Factory.add_document(:draft, :hub, folder: :nested, state: :draft)
      |> Factory.add_file(:file, :hub, folder: :nested)
      |> Factory.add_link(:link, :hub, folder: :nested)
      |> Factory.add_document(:sibling, :hub)
      |> Factory.preload(:folder, [:node, :resource_hub])
      |> Factory.preload(:document, [:node, :resource_hub])
      |> Factory.add_comment(:comment, :document)
      |> Factory.add_inline_thread(:thread, :document, from: 1, to: 6, quote: "Hello")
      |> Factory.add_reactions(:reaction, :document)

    [message] = ctx.thread.messages
    ctx = ctx |> Map.put(:message, message) |> Factory.add_reactions(:message_reaction, :message)
    resources = [ctx.folder, ctx.nested, ctx.document, ctx.draft, ctx.file, ctx.link]
    nodes = Enum.map(resources, &Repo.preload(&1, :node).node)

    activities =
      for node <- nodes do
        Operately.ActivitiesFixtures.activity_fixture(
          author_id: ctx.creator.id,
          action: "resource_hub_parent_folder_edited",
          content: %{"node_id" => node.id, "resource_type" => to_string(node.type)}
        )
      end

    kept = Operately.ActivitiesFixtures.activity_fixture(
      author_id: ctx.creator.id,
      action: "resource_hub_document_created",
      content: %{"node_id" => ctx.sibling.node_id}
    )

    upload = Operately.ActivitiesFixtures.activity_fixture(
      author_id: ctx.creator.id,
      action: "resource_hub_file_created",
      content: %{"files" => [%{"node_id" => ctx.file.node_id, "file_id" => ctx.file.id}]}
    )
    assert {:ok, _} = SourceIndexer.sync("resource_hub_document", ctx.document.id)
    entry = Repo.get_by!(Entry, source_type: :resource_hub_document, source_id: ctx.document.id)
    list = Repo.get!(SubscriptionList, ctx.document.subscription_list_id)

    assert {:ok, _} = ResourceHubFolderDeleting.run(ctx.creator, ctx.folder)

    for record <- resources ++ nodes ++ activities ++ [upload, entry, list, ctx.comment, ctx.thread, message, ctx.reaction, ctx.message_reaction] do
      refute Repo.reload(record, with_deleted: true)
    end

    assert Repo.reload!(ctx.sibling)
    assert Repo.reload!(kept)
    refute Repo.get_by(Activity, action: "resource_hub_folder_deleted", author_id: ctx.creator.id)
    assert {:error, :not_found} = ResourceHubFolderDeleting.run(ctx.creator, ctx.folder)
    assert {:error, :not_found} = ResourceHubFolderCreating.run(ctx.creator, ctx.hub, %{name: "Late folder", parent_folder_id: ctx.folder.id})
  end

  test "cleans up an inline thread committed while deleting its parent folder" do
    Sandbox.unboxed_run(Repo, fn ->
      ctx =
        %{}
        |> Factory.setup()
        |> Factory.add_space(:space)
        |> Factory.add_resource_hub(:hub, :space, :creator)
        |> Factory.add_folder(:folder, :hub)
        |> Factory.add_document(:document, :hub, folder: :folder, content: RichText.rich_text("Hello world"))
        |> Factory.preload(:folder, [:node, :resource_hub])

      test = self()

      try do
        writer =
          Task.async(fn ->
            Sandbox.unboxed_run(Repo, fn ->
              Repo.transaction(fn ->
                attrs = %{source_version: 1, from: 1, to: 6, quote: "Hello", content: RichText.rich_text("My comment")}
                assert {:ok, thread} = InlineThreadCreating.run(ctx.creator, ctx.document, attrs)
                send(test, {:thread_written, thread})

                receive do
                  :commit -> :ok
                after
                  5_000 -> Repo.rollback(:test_timeout)
                end
              end)
            end)
          end)

        assert_receive {:thread_written, thread}, 2_000
        deleter = Task.async(fn -> Sandbox.unboxed_run(Repo, fn -> ResourceHubFolderDeleting.run(ctx.creator, ctx.folder) end) end)
        assert Task.yield(deleter, 100) == nil
        send(writer.pid, :commit)
        assert {:ok, :ok} = Task.await(writer)
        assert {:ok, _} = Task.await(deleter)

        assert [message] = thread.messages
        refute Repo.reload(thread)
        refute Repo.reload(message)
      after
        Repo.delete!(ctx.company)
        Repo.delete!(ctx.account)
      end
    end)
  end

  test "deleting a nested link waits for the folder deletion" do
    Sandbox.unboxed_run(Repo, fn ->
      {:ok, ctx} =
        Repo.transaction(fn ->
          %{}
          |> Factory.setup()
          |> Factory.add_space(:space)
          |> Factory.add_resource_hub(:hub, :space, :creator)
          |> Factory.add_folder(:folder, :hub)
          |> Factory.add_link(:link, :hub, folder: :folder)
          |> Factory.preload(:folder, [:node, :resource_hub])
          |> Factory.preload(:link, [:node, :resource_hub])
        end)

      link_deletion =
        Task.async(fn ->
          Sandbox.unboxed_run(Repo, fn ->
            receive do
              :delete -> ResourceHubLinkDeleting.run(ctx.creator, ctx.link)
            end
          end)
        end)

      try do
        assert {:ok, {:ok, _}} =
                 Repo.transaction(fn ->
                   assert {:ok, _} = Locking.lock_for_update(Repo, ctx.hub)
                   send(link_deletion.pid, :delete)
                   assert Task.yield(link_deletion, 100) == nil
                   ResourceHubFolderDeleting.run(ctx.creator, ctx.folder)
                 end)

        assert {:error, :not_found} = Task.await(link_deletion)
      after
        Task.shutdown(link_deletion, :brutal_kill)
        Repo.delete!(ctx.company)
        Repo.delete!(ctx.account)
      end
    end)
  end
end
