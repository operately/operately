defmodule Operately.Data.Change138RepairPendingLegacyBlobsTest do
  use Operately.DataCase

  alias Operately.Blobs
  alias Operately.Blobs.Attachment
  alias Operately.Data.Change138RepairPendingLegacyBlobs, as: Change
  alias Operately.ResourceHubs.DocumentVersion

  setup do
    Factory.setup(%{})
    |> Factory.add_space(:space, company_permissions: Operately.Access.Binding.no_access())
    |> Factory.add_space_member(:reader, :space, permissions: :view_access)
    |> Factory.add_company_member(:outsider)
    |> Factory.preload(:reader, :account)
    |> Factory.preload(:outsider, :account)
    |> Factory.add_resource_hub(:hub, :space, :creator)
  end

  test "restores a legacy discussion image for readers of the space", ctx do
    ctx = ctx |> Factory.add_messages_board(:board, :space) |> Factory.add_message(:discussion, :board)
    image = blob_fixture(ctx)
    body = content([%{"id" => image.id, "src" => "/blobs/#{image.id}", "status" => "uploaded"}])
    ctx.discussion |> change(body: body) |> Repo.update!()

    refute Blobs.get_for_download(ctx.reader.account, image.id)
    Change.run()

    assert Blobs.get_for_download(ctx.reader.account, image.id)
    refute Blobs.get_for_download(ctx.outsider.account, image.id)
  end

  test "links a shared upload to both the document and its history, even on retry", ctx do
    blob = blob_fixture(ctx)
    short = Operately.ShortUuid.encode!(blob.id)
    body = content([%{"src" => %{"id" => short, "url" => "/blobs/#{blob.id}"}}])
    ctx = Factory.add_document(ctx, :doc, :hub, content: body)
    [version] = DocumentVersion.list_for_document(ctx.doc.id)

    Change.run()

    assert Repo.reload!(blob).status == :uploaded
    link = Repo.get_by!(Attachment, blob_id: blob.id, resource_type: "document", resource_id: ctx.doc.id)
    assert Repo.get_by!(Attachment, blob_id: blob.id, resource_type: "document_version", resource_id: version.id)

    # Simulate an interruption after the links commit but before the status changes.
    blob |> Repo.reload!() |> change(status: :pending) |> Repo.update!()
    Change.run()

    assert Repo.reload!(blob).status == :uploaded
    assert Repo.get!(Attachment, link.id)
  end

  test "repairs avatars, files and previews through their direct references", ctx do
    ctx = Factory.add_file(ctx, :file, :hub)
    avatar = blob_fixture(ctx)
    file = blob_fixture(ctx)
    preview = blob_fixture(ctx)
    ctx.creator |> change(avatar_blob_id: avatar.id) |> Repo.update!()
    ctx.file |> change(blob_id: file.id, preview_blob_id: preview.id) |> Repo.update!()

    ctx =
      ctx
      |> Factory.add_project_template(:template, :space)
      |> Map.merge(%{source: blob_fixture(ctx), preview: blob_fixture(ctx)})
      |> Factory.add_project_template_resource_file(:resource, :template, :source, preview_blob: :preview)

    Change.run()

    for blob <- [avatar, file, preview, ctx.source, ctx.preview] do
      assert Repo.reload!(blob).status == :uploaded
    end
  end

  test "skips unrelated, ambiguous, cross-company and non-legacy uploads", ctx do
    foreign = blob_fixture(Factory.setup(%{}))
    unreferenced = blob_fixture(ctx)
    ambiguous = blob_fixture(ctx)
    blobs = [foreign, blob_fixture(ctx, attachment_state: :fresh), blob_fixture(ctx, attachment_state: :claimed), blob_fixture(ctx, status: :deleted), blob_fixture(ctx, status: :uploaded)]
    body = content(Enum.map(blobs, &%{"id" => &1.id}) ++ [%{"id" => ambiguous.id, "src" => "/blobs/#{foreign.id}"}])
    ctx.creator |> change(description: body, avatar_blob_id: foreign.id) |> Repo.update!()

    Change.run()

    for blob <- [unreferenced, ambiguous | blobs] do
      assert Repo.reload!(blob).status == blob.status
      refute Repo.get_by(Attachment, blob_id: blob.id)
    end
  end

  defp blob_fixture(ctx, attrs \\ []) do
    Operately.BlobsFixtures.blob_fixture(%{company_id: ctx.company.id, author_id: ctx.creator.id})
    |> change(Keyword.put_new(attrs, :attachment_state, :legacy))
    |> Repo.update!()
  end

  defp content(attrs) do
    nodes = Enum.map(attrs, &%{"type" => "blob", "attrs" => &1})
    %{"type" => "doc", "content" => [%{"type" => "paragraph", "content" => nodes}]}
  end
end
