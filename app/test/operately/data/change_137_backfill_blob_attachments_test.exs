defmodule Operately.Data.Change137BackfillBlobAttachmentsTest do
  use Operately.DataCase

  alias Operately.Blobs.Attachment
  alias Operately.Data.Change137BackfillBlobAttachments, as: Change
  alias Operately.ResourceHubs.DocumentVersion

  setup do
    Factory.setup(%{})
    |> Factory.add_space(:space)
    |> Factory.add_resource_hub(:hub, :space, :creator)
    |> Factory.add_company_member(:editor)
  end

  test "links repeated short IDs once per parent and preserves links on reruns", ctx do
    blob = upload(ctx)
    missing = Ecto.UUID.generate()

    short = Operately.ShortUuid.encode!(blob.id)
    body = content([%{"src" => "/blobs/#{short}"}, %{"src" => %{"id" => short, "url" => "/blobs/#{blob.id}"}}, %{"id" => missing}])
    ctx = Factory.add_document(ctx, :doc, :hub, content: body)
    [version] = DocumentVersion.list_for_document(ctx.doc.id)

    Change.run()

    assert linked?(blob, "document_version", version)
    link = linked?(blob, "document", ctx.doc)
    assert link

    Change.run()
    assert linked?(blob, "document", ctx.doc).id == link.id
    assert Repo.aggregate(Attachment, :count) == 2
  end

  test "only completed legacy uploads with a matching company qualify", ctx do
    other = Factory.setup(%{})
    foreign = upload(other)
    pending = upload(ctx, status: :pending)
    fresh = upload(ctx, attachment_state: :fresh)
    claimed = upload(ctx, attachment_state: :claimed)
    invalid = upload(ctx)
    blobs = [foreign, pending, fresh, claimed]
    body = content(Enum.map(blobs, &%{"id" => &1.id}) ++ [%{"id" => invalid.id, "src" => "/blobs/#{fresh.id}"}])
    Factory.add_document(ctx, :doc, :hub, content: body)
    other.creator |> change(description: content([%{"id" => foreign.id}])) |> Repo.update!()
    ctx.creator |> change(description: content([%{"id" => foreign.id}])) |> Repo.update!()

    Change.run()

    assert linked?(foreign, "person", other.creator)
    assert Repo.aggregate(Attachment, :count) == 1
    assert Repo.reload!(fresh).attachment_state == :fresh
  end

  test "existing references need no matching uploader or activity history", ctx do
    blob = upload(ctx, author_id: ctx.editor.id)
    body = content([%{"id" => blob.id}])

    ctx =
      ctx
      |> Factory.add_project_template(:template, :space)
      |> Factory.add_project_template_resource_document(:copy, :template, content: body)
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_discussion(:discussion, :project)

    ctx.project |> change(description: body) |> Repo.update!()
    ctx.discussion |> change(body: body) |> Repo.update!()

    Change.run()
    assert linked?(blob, "project_template_document", ctx.copy)
    assert linked?(blob, "project", ctx.project)
    assert linked?(blob, "message", ctx.discussion)
  end

  test "an edit that removes a file keeps the link only in the original version", ctx do
    removed = upload(ctx)
    kept = upload(ctx)
    ctx = Factory.add_document(ctx, :doc, :hub, content: content([%{"id" => removed.id}, %{"id" => kept.id}]))
    original = Repo.preload(ctx.doc, [:resource_hub, :node])
    assert {:ok, edited} = Operately.Operations.ResourceHubDocumentEditing.run(ctx.editor, original, %{name: original.name, content: content([%{"id" => kept.id}])})
    Change.run()

    [first, second] = DocumentVersion.list_for_document(edited.id) |> Enum.sort_by(& &1.version_number)
    refute linked?(removed, "document", edited)
    assert linked?(removed, "document_version", first)
    refute linked?(removed, "document_version", second)
    assert linked?(kept, "document", edited)
    assert linked?(kept, "document_version", second)
  end

  test "processes references across batch boundaries and preserves previously tracked attachments", ctx do
    blob = upload(ctx)
    ctx = Factory.add_document(ctx, :doc, :hub, content: content([%{"id" => blob.id}]))
    [first] = DocumentVersion.list_for_document(ctx.doc.id)

    versions =
      for n <- 2..252 do
        first |> Map.take([:document_id, :title, :editor_id, :content, :inserted_at]) |> Map.merge(%{id: Ecto.UUID.generate(), version_number: n, origin: :edited})
      end

    Repo.insert_all(DocumentVersion, versions)
    ctx.doc |> change(current_version: 252) |> Repo.update!()
    existing = Repo.insert!(%Attachment{resource_type: "document_version", resource_id: first.id, blob_id: blob.id})

    Change.run()

    assert Repo.get!(Attachment, existing.id)
    assert Repo.aggregate(Attachment, :count) == 253
  end

  defp upload(ctx, attrs \\ []) do
    Operately.BlobsFixtures.blob_fixture(%{company_id: ctx.company.id, author_id: ctx.creator.id, status: :uploaded})
    |> change(attrs)
    |> Repo.update!()
  end

  defp content(attrs), do: %{"type" => "doc", "content" => Enum.map(attrs, &%{"type" => "blob", "attrs" => &1})}

  defp linked?(blob, type, parent), do: Repo.get_by(Attachment, blob_id: blob.id, resource_type: type, resource_id: parent.id)
end
