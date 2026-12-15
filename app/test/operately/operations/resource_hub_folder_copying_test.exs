defmodule Operately.Operations.ResourceHubFolderCopyingTest do
  use Operately.DataCase

  import Ecto.Query, only: [from: 2]

  import Operately.NotificationsFixtures

  alias Operately.ResourceHubs
  alias Operately.ResourceHubs.DocumentVersion
  alias Operately.ResourceHubs.Node
  alias Operately.Notifications.SubscriptionList
  alias Operately.Support.RichText

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_resource_hub(:hub, :space, :creator)
    |> Factory.add_folder(:folder1, :hub)
    |> Factory.preload(:folder1, [:node, :resource_hub])
  end

  test "each document must have its own verified attachment before the folder can be copied", ctx do
    ctx = Factory.add_blob(ctx, :blob)
    content = %{"type" => "doc", "content" => [%{"type" => "blob", "attrs" => %{"id" => ctx.blob.id}}]}

    ctx =
      ctx
      |> Factory.add_document(:first, :hub, folder: :folder1, content: content)
      |> Factory.add_document(:second, :hub, folder: :folder1, content: content)
      |> Factory.attach_blob(:blob, "document", :first)

    assert {:error, :not_found} = Operately.Operations.ResourceHubFolderCopying.run(ctx.creator, ctx.folder1, ctx.hub, %{})
    assert ResourceHubs.count_children(ctx.hub) == 3

    ctx = Factory.attach_blob(ctx, :blob, "document", :second)
    assert {:ok, copy} = Operately.Operations.ResourceHubFolderCopying.run(ctx.creator, ctx.folder1, ctx.hub, %{})
    docs = Repo.all(from d in ResourceHubs.Document, join: n in assoc(d, :node), where: n.parent_folder_id == ^copy.id)
    assert length(docs) == 2

    for doc <- docs do
      [version] = DocumentVersion.list_for_document(doc.id)
      assert Repo.get_by!(Operately.Blobs.Attachment, resource_id: doc.id, blob_id: ctx.blob.id)
      assert Repo.get_by!(Operately.Blobs.Attachment, resource_id: version.id, blob_id: ctx.blob.id)
    end
  end

  describe "Copy content" do
    test "folder and its nested content are copied", ctx do
      ctx = create_nested_content(ctx)

      assert ResourceHubs.count_children(ctx.folder1) == 7
      assert ResourceHubs.count_children(ctx.folder2) == 3
      assert ResourceHubs.count_children(ctx.hub) == 11

      folders = ResourceHubs.list_folders(ctx.hub)

      assert length(folders) == 2
      Enum.each([ctx.folder1, ctx.folder2], fn f ->
        assert Enum.find(folders, &(&1.id == f.id))
      end)

      {:ok, _} = Operately.Operations.ResourceHubFolderCopying.run(ctx.creator, ctx.folder1, ctx.hub, %{})

      assert ResourceHubs.count_children(ctx.folder1) == 7
      assert ResourceHubs.count_children(ctx.folder2) == 3
      assert ResourceHubs.count_children(ctx.hub) == 22

      folders = ResourceHubs.list_folders(ctx.hub)

      assert length(folders) == 4

      folders = Enum.filter(folders, &(&1.id not in [ctx.folder1.id, ctx.folder2.id]))

      assert length(folders) == 2
      Enum.each(folders, fn f ->
        assert ResourceHubs.count_children(f) in [3, 7]
      end)
    end

    test "empty folder is copied", ctx do
      assert ResourceHubs.count_children(ctx.folder1) == 0
      assert ResourceHubs.count_children(ctx.hub) == 1

      assert_folder_content(ctx.folder1)

      {:ok, _} = Operately.Operations.ResourceHubFolderCopying.run(ctx.creator, ctx.folder1, ctx.hub, %{})

      assert ResourceHubs.count_children(ctx.folder1) == 0
      assert ResourceHubs.count_children(ctx.hub) == 2

      folders = ResourceHubs.list_folders(ctx.hub)

      Enum.each(folders, fn f ->
        assert_folder_content(f)
      end)
    end

    test "copies published documents at every depth and leaves original drafts private", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:editor, :space)
        |> Factory.add_folder(:nested, :hub, :folder1)
        |> Factory.add_folder(:drafts_only, :hub, :nested)
        |> Factory.add_document(:root_published, :hub, folder: :folder1, name: "Published root", content: RichText.rich_text("Published root body"))
        |> Factory.add_document(:nested_published, :hub, folder: :nested, name: "Published nested", content: RichText.rich_text("Published nested body"))
        |> Factory.add_document(:author_draft, :hub, folder: :folder1, state: :draft, name: "Private author root", content: RichText.rich_text("Private author root body"))
        |> Factory.add_document(:nested_draft, :hub, folder: :nested, state: :draft, name: "Private author nested", content: RichText.rich_text("Private author nested body"))
        |> Factory.add_document(:editor_draft, :hub, folder: :nested, author: :editor, state: :draft, name: "Private editor nested", content: RichText.rich_text("Private editor nested body"))
        |> Factory.add_document(:leaf_draft, :hub, folder: :drafts_only, author: :editor, state: :draft, name: "Private editor leaf", content: RichText.rich_text("Private editor leaf body"))
        |> Factory.preload(:folder1, [:node, :resource_hub])

      subscription_lists_before = Repo.aggregate(SubscriptionList, :count)
      assert {:ok, copied_root} = Operately.Operations.ResourceHubFolderCopying.run(ctx.editor, ctx.folder1, ctx.hub, %{})

      [copied_nested] = ResourceHubs.list_folders(copied_root)
      [copied_drafts_only] = ResourceHubs.list_folders(copied_nested)
      assert ResourceHubs.count_children(copied_root) == 2
      assert ResourceHubs.count_children(copied_nested) == 2
      assert ResourceHubs.list_documents(copied_drafts_only) == []
      assert ResourceHubs.count_children(copied_drafts_only) == 0
      assert Repo.aggregate(SubscriptionList, :count) == subscription_lists_before + 2

      for {copied_folder, source_document} <- [
            {copied_root, ctx.root_published},
            {copied_nested, ctx.nested_published}
          ] do
        [copy] = ResourceHubs.list_documents(copied_folder)
        assert copy.id != source_document.id
        assert copy.node_id != source_document.node_id
        assert copy.name == source_document.name
        assert copy.content == source_document.content
        assert copy.state == :published
        assert length(DocumentVersion.list_for_document(copy.id)) == 1
      end

      for draft <- [ctx.author_draft, ctx.nested_draft, ctx.editor_draft, ctx.leaf_draft] do
        assert %{id: id, author_id: author_id, state: :draft, name: name, content: content} = Repo.reload!(draft)
        assert {id, author_id, name, content} == {draft.id, draft.author_id, draft.name, draft.content}
        assert DocumentVersion.list_for_document(draft.id) == []
      end

      assert Enum.map(list_visible_documents(ctx.folder1, ctx.creator), & &1.id) |> Enum.sort() ==
               Enum.sort([ctx.root_published.id, ctx.author_draft.id])

      assert Enum.map(list_visible_documents(ctx.folder1, ctx.editor), & &1.id) == [ctx.root_published.id]

      assert Enum.map(list_visible_documents(ctx.nested, ctx.creator), & &1.id) |> Enum.sort() ==
               Enum.sort([ctx.nested_published.id, ctx.nested_draft.id])

      assert Enum.map(list_visible_documents(ctx.nested, ctx.editor), & &1.id) |> Enum.sort() ==
               Enum.sort([ctx.nested_published.id, ctx.editor_draft.id])

      assert Enum.map(list_visible_documents(ctx.drafts_only, ctx.editor), & &1.id) == [ctx.leaf_draft.id]
      assert list_visible_documents(ctx.drafts_only, ctx.creator) == []
    end

    test "document within folder is copied", ctx do
      ctx =
        ctx
        |> Factory.add_document(:doc, :hub, folder: :folder1)
        |> Factory.preload(:doc, :node)

      assert ResourceHubs.count_children(ctx.folder1) == 1
      assert ResourceHubs.count_children(ctx.hub) == 2

      assert_document_content(ctx.doc, ctx.creator)

      {:ok, _} =
        Operately.Operations.ResourceHubDocumentEditing.run(ctx.creator, Repo.preload(ctx.doc, [:resource_hub, :node]), %{
          name: "Edited before copy",
          content: RichText.rich_text("Edited content")
        })

      assert length(DocumentVersion.list_for_document(ctx.doc.id)) == 2

      {:ok, _} = Operately.Operations.ResourceHubFolderCopying.run(ctx.creator, ctx.folder1, ctx.hub, %{})

      assert ResourceHubs.count_children(ctx.folder1) == 1
      assert ResourceHubs.count_children(ctx.hub) == 4

      folders = ResourceHubs.list_folders(ctx.hub)

      assert length(folders) == 2

      Enum.each(folders, fn f ->
        assert ResourceHubs.count_children(f) == 1

        docs = ResourceHubs.list_documents(f)
        assert length(docs) == 1
        doc = hd(docs)

        if doc.id == ctx.doc.id do
          assert length(DocumentVersion.list_for_document(doc.id)) == 2
        else
          versions = DocumentVersion.list_for_document(doc.id)
          assert length(versions) == 1
          assert hd(versions).version_number == 1
          assert hd(versions).origin == :created
          assert hd(versions).title == "Edited before copy"
          assert doc.current_version == 1
        end
      end)
    end

    test "file within folder is copied", ctx do
      ctx =
        ctx
        |> Factory.add_file(:file, :hub, folder: :folder1)
        |> Factory.preload(:file, :node)

      assert ResourceHubs.count_children(ctx.folder1) == 1
      assert ResourceHubs.count_children(ctx.hub) == 2

      assert_file_content(ctx.file, ctx.creator)

      {:ok, _} = Operately.Operations.ResourceHubFolderCopying.run(ctx.creator, ctx.folder1, ctx.hub, %{})

      assert ResourceHubs.count_children(ctx.folder1) == 1
      assert ResourceHubs.count_children(ctx.hub) == 4

      folders = ResourceHubs.list_folders(ctx.hub)

      assert length(folders) == 2

      Enum.each(folders, fn f ->
        assert ResourceHubs.count_children(f) == 1

        files = ResourceHubs.list_files(f)
        assert length(files) == 1
        assert_file_content(hd(files), ctx.creator)
      end)
    end

    test "link within folder is copied", ctx do
      ctx =
        ctx
        |> Factory.add_link(:link, :hub, folder: :folder1)
        |> Factory.preload(:link, :node)

      assert ResourceHubs.count_children(ctx.folder1) == 1
      assert ResourceHubs.count_children(ctx.hub) == 2

      assert_link_content(ctx.link, ctx.creator)

      {:ok, _} = Operately.Operations.ResourceHubFolderCopying.run(ctx.creator, ctx.folder1, ctx.hub, %{})

      assert ResourceHubs.count_children(ctx.folder1) == 1
      assert ResourceHubs.count_children(ctx.hub) == 4

      folders = ResourceHubs.list_folders(ctx.hub)

      assert length(folders) == 2

      Enum.each(folders, fn f ->
        assert ResourceHubs.count_children(f) == 1

        links = ResourceHubs.list_links(f)
        assert length(links) == 1
        assert_link_content(hd(links), ctx.creator)
      end)
    end
  end

  describe "Copy folder to different location" do
    setup ctx do
      ctx
      |> Factory.add_folder(:copied_folder, :hub, :folder1)
      |> Factory.preload(:copied_folder, [:node, :resource_hub])
      |> Factory.add_document(:doc, :hub, folder: :copied_folder)
      |> Factory.add_file(:file1, :hub, folder: :copied_folder)
      |> Factory.add_link(:link, :hub, folder: :copied_folder)
    end

    test "folder is copied to another folder in the same Resource Hub", ctx do
      ctx = Factory.add_folder(ctx, :dest_folder, :hub)

      assert ResourceHubs.count_children(ctx.hub) == 6
      assert ResourceHubs.count_children(ctx.folder1) == 1
      assert ResourceHubs.count_children(ctx.dest_folder) == 0

      {:ok, _} = Operately.Operations.ResourceHubFolderCopying.run(ctx.creator, ctx.copied_folder, ctx.hub, %{
        parent_folder_id: ctx.dest_folder.id,
      })

      assert ResourceHubs.count_children(ctx.hub) == 10
      assert ResourceHubs.count_children(ctx.folder1) == 1
      assert ResourceHubs.count_children(ctx.dest_folder) == 1

      new_folder = ResourceHubs.list_folders(ctx.dest_folder) |> hd()

      assert new_folder.name == "copied_folder"
      assert new_folder.node.name == nil
      assert new_folder.node.type == :folder
      assert ResourceHubs.count_children(new_folder) == 3
    end


    test "folder is copied to the root of another Resource Hub", ctx do
      ctx = Factory.add_resource_hub(ctx, :dest_hub, :space, :creator)

      assert ResourceHubs.count_children(ctx.hub) == 5
      assert ResourceHubs.count_children(ctx.dest_hub) == 0

      {:ok, _} = Operately.Operations.ResourceHubFolderCopying.run(ctx.creator, ctx.copied_folder, ctx.dest_hub, %{})

      assert ResourceHubs.count_children(ctx.hub) == 5
      assert ResourceHubs.count_children(ctx.dest_hub) == 4

      new_folder = ResourceHubs.list_folders(ctx.dest_hub) |> hd()

      assert new_folder.name == "copied_folder"
      assert new_folder.node.name == nil
      assert new_folder.node.type == :folder
      assert ResourceHubs.count_children(new_folder) == 3
    end

    test "folder is copied to another folder in another Resource Hub", ctx do
      ctx =
        ctx
        |> Factory.add_resource_hub(:dest_hub, :space, :creator)
        |> Factory.add_folder(:dest_folder, :dest_hub)

      assert ResourceHubs.count_children(ctx.hub) == 5
      assert ResourceHubs.count_children(ctx.dest_hub) == 1
      assert ResourceHubs.count_children(ctx.dest_folder) == 0

      {:ok, _} = Operately.Operations.ResourceHubFolderCopying.run(ctx.creator, ctx.copied_folder, ctx.dest_hub, %{
        parent_folder_id: ctx.dest_folder.id,
      })

      assert ResourceHubs.count_children(ctx.hub) == 5
      assert ResourceHubs.count_children(ctx.dest_hub) == 5
      assert ResourceHubs.count_children(ctx.dest_folder) == 1

      new_folder = ResourceHubs.list_folders(ctx.dest_folder) |> hd()

      assert new_folder.name == "copied_folder"
      assert new_folder.node.name == nil
      assert new_folder.node.type == :folder
      assert ResourceHubs.count_children(new_folder) == 3
    end
  end

  describe "Subscriptions" do
    setup ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:mike, :space)
        |> Factory.add_document(:doc1, :hub, folder: :folder1)
        |> Factory.add_file(:file1, :hub, folder: :folder1)
        |> Factory.add_link(:link1, :hub, folder: :folder1)

      create_subscriptions(people: [ctx.creator, ctx.mike], parents: [ctx.doc1, ctx.file1, ctx.link1])

      ctx
      |> Factory.preload(:doc1, [subscription_list: :subscriptions])
      |> Factory.preload(:file1, [subscription_list: :subscriptions])
      |> Factory.preload(:link1, [subscription_list: :subscriptions])
    end

    test "subscriptions list and active subscriptions are copied", ctx do
      assert ResourceHubs.count_children(ctx.folder1) == 3
      assert ResourceHubs.count_children(ctx.hub) == 4

      folders = ResourceHubs.list_folders(ctx.hub)
      assert length(folders) == 1

      {:ok, _} = Operately.Operations.ResourceHubFolderCopying.run(ctx.creator, ctx.folder1, ctx.hub, %{})

      assert ResourceHubs.count_children(ctx.folder1) == 3
      assert ResourceHubs.count_children(ctx.hub) == 8

      folders = ResourceHubs.list_folders(ctx.hub)
      assert length(folders) == 2

      folder = Enum.find(folders, &(&1.id != ctx.folder1.id))

      docs = ResourceHubs.list_documents(folder)
      assert length(docs) == 1
      assert_subscriptions_copied(ctx, hd(docs), ctx.doc1)
      assert_subscription_list_parent_id(hd(docs), ctx.doc1)

      files = ResourceHubs.list_files(folder)
      assert length(files) == 1
      assert_subscriptions_copied(ctx, hd(files), ctx.file1)
      assert_subscription_list_parent_id(hd(files), ctx.file1)

      links = ResourceHubs.list_links(folder)
      assert length(links) == 1
      assert_subscriptions_copied(ctx, hd(links), ctx.link1)
      assert_subscription_list_parent_id(hd(links), ctx.link1)
    end
  end

  #
  # Steps
  #

  defp assert_folder_content(folder) do
    assert folder.name == "folder1"
    assert folder.node.name == nil
    assert folder.node.type == :folder
  end

  defp assert_document_content(document, creator) do
    assert document.name == "Document"
    assert document.node.type == :document
    assert document.content == RichText.rich_text("Content")
    assert document.author_id == creator.id
  end

  defp assert_file_content(file, creator) do
    assert file.name == "some name"
    assert file.node.name == nil
    assert file.node.type == :file
    assert file.description == RichText.rich_text("Content")
    assert file.author_id == creator.id
  end

  defp assert_link_content(link, creator) do
    assert link.name == "Link"
    assert link.node.name == nil
    assert link.node.type == :link
    assert link.description == RichText.rich_text("Description")
    assert link.url == "http://localhost:4000"
    assert link.type == :other
    assert link.author_id == creator.id
  end

  defp assert_subscriptions_copied(ctx, new_resource, original_resource) do
    new_resource = Repo.preload(new_resource, [subscription_list: :subscriptions])
    refute new_resource.subscription_list.id == original_resource.subscription_list.id

    assert length(new_resource.subscription_list.subscriptions) == 2
    assert Enum.find(new_resource.subscription_list.subscriptions, &(&1.person_id == ctx.creator.id))
    assert Enum.find(new_resource.subscription_list.subscriptions, &(&1.person_id == ctx.mike.id))
  end

  defp assert_subscription_list_parent_id(resource, original_resource) do
    {:ok, _} = SubscriptionList.get(:system, parent_id: resource.id)
    {:ok, _} = SubscriptionList.get(:system, parent_id: original_resource.id)
    refute resource.id == original_resource.id
  end

  #
  # Setup
  #

  defp create_nested_content(ctx) do
    ctx
    |> Factory.add_document(:doc1, :hub, folder: :folder1)
    |> Factory.add_document(:doc2, :hub, folder: :folder1)
    |> Factory.add_file(:file1, :hub, folder: :folder1)
    |> Factory.add_file(:file2, :hub, folder: :folder1)
    |> Factory.add_link(:link1, :hub, folder: :folder1)
    |> Factory.add_link(:link2, :hub, folder: :folder1)
    |> Factory.add_folder(:folder2, :hub, :folder1)
    |> Factory.add_document(:doc3, :hub, folder: :folder2)
    |> Factory.add_file(:file3, :hub, folder: :folder2)
    |> Factory.add_link(:link3, :hub, folder: :folder2)
  end

  defp create_subscriptions(people: people, parents: parents) do
    Enum.each(parents, fn parent ->
      {:ok, list} = SubscriptionList.get(:system, parent_id: parent.id)

      Enum.each(people, fn person ->
        subscription_fixture(subscription_list_id: list.id, person_id: person.id)
      end)
    end)
  end

  defp list_visible_documents(folder, author) do
    from(n in Node, where: n.parent_folder_id == ^folder.id)
    |> Node.preload_content(author)
    |> Repo.all()
    |> Enum.map(& &1.document)
    |> Enum.reject(&is_nil/1)
  end
end
