defmodule Operately.Data.Change137BackfillBlobAttachmentsTest do
  use Operately.DataCase

  alias Ecto.Adapters.SQL.Sandbox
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

  test "the backfill waits for a concurrent edit and only links removed files to the original version" do
    Sandbox.unboxed_run(Repo, fn ->
      {ctx, removed, kept} = committed_document()
      doc = Repo.preload(ctx.doc, [:resource_hub, :node])

      {:ok, backfill} =
        Repo.transaction(fn ->
          assert {:ok, _} = Operately.Operations.ResourceHubDocumentEditing.run(ctx.creator, doc, %{name: doc.name, content: content([%{"id" => kept.id}])})
          start_backfill([removed.id, kept.id])
        end)

      links = Task.await(backfill)
      [first, second] = DocumentVersion.list_for_document(doc.id) |> Enum.sort_by(& &1.version_number)

      refute {removed.id, "document", doc.id} in links
      assert {removed.id, "document_version", first.id} in links
      refute {removed.id, "document_version", second.id} in links
      assert {kept.id, "document", doc.id} in links
      assert {kept.id, "document_version", second.id} in links
    end)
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

  defp committed_document do
    {:ok, {ctx, removed, kept}} =
      Repo.transaction(fn ->
        ctx = Factory.setup(%{}) |> Factory.add_space(:space) |> Factory.add_resource_hub(:hub, :space, :creator)
        removed = upload(ctx)
        kept = upload(ctx)
        ctx = Factory.add_document(ctx, :doc, :hub, content: content([%{"id" => removed.id}, %{"id" => kept.id}]))
        {ctx, removed, kept}
      end)

    on_exit(fn ->
      Sandbox.unboxed_run(Repo, fn ->
        Repo.delete!(removed)
        Repo.delete!(kept)
        Repo.delete!(ctx.company)
        Repo.delete!(ctx.account)
        Repo.delete_all(from s in Operately.Notifications.SubscriptionList, where: s.id == ^ctx.doc.subscription_list_id)
      end)
    end)

    {ctx, removed, kept}
  end

  defp start_backfill(blob_ids) do
    editor = self()

    task =
      Task.async(fn ->
        # Run on a separate connection and roll back the migration when the task exits.
        :ok = Sandbox.checkout(Repo)
        [[pid]] = Repo.query!("SELECT pg_backend_pid()").rows
        send(editor, {:backfill, pid})
        Change.run()
        Repo.all(from a in Attachment, where: a.blob_id in ^blob_ids, select: {a.blob_id, a.resource_type, a.resource_id})
      end)

    assert_receive {:backfill, pid}, 2_000
    assert_waiting_on_edit(pid, 200)
    task
  end

  defp assert_waiting_on_edit(pid, attempts) do
    [[blocked]] = Repo.query!("SELECT pg_backend_pid() = ANY(pg_blocking_pids($1))", [pid]).rows

    unless blocked do
      assert attempts > 0, "the backfill did not wait for the document edit"
      Process.sleep(10)
      assert_waiting_on_edit(pid, attempts - 1)
    end
  end

  defp upload(ctx, attrs \\ []) do
    Operately.BlobsFixtures.blob_fixture(%{company_id: ctx.company.id, author_id: ctx.creator.id, status: :uploaded})
    |> change(attrs)
    |> Repo.update!()
  end

  defp content(attrs), do: %{"type" => "doc", "content" => Enum.map(attrs, &%{"type" => "blob", "attrs" => &1})}

  defp linked?(blob, type, parent), do: Repo.get_by(Attachment, blob_id: blob.id, resource_type: type, resource_id: parent.id)
end
