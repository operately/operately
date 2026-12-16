defmodule Operately.Blobs.DownloadAccessTest do
  use Operately.DataCase

  alias Operately.Access.Binding
  alias Operately.Blobs
  alias Operately.ResourceHubs.DocumentVersion
  alias Operately.Support.QueryCounter

  setup do
    Factory.setup(%{})
    |> Factory.add_space(:private, company_permissions: Binding.no_access())
    |> Factory.add_space_member(:reader, :private, permissions: :view_access)
    |> Factory.add_company_member(:outsider)
    |> Factory.preload(:reader, :account)
    |> Factory.preload(:outsider, :account)
    |> Factory.add_resource_hub(:hub, :private, :creator)
    |> Factory.add_blob(:blob)
  end

  test "a document attachment takes at most three queries", ctx do
    ctx = ctx |> Factory.add_document(:doc, :hub) |> Factory.attach_blob(:blob, "document", :doc)

    {blob, counts} = QueryCounter.count_selects(fn -> Blobs.get_for_download(ctx.reader.account, ctx.blob.id) end)

    assert blob.id == ctx.blob.id
    assert Enum.sum(Map.values(counts)) <= 3
  end

  test "only a completed fresh upload can be previewed without a parent", ctx do
    refute Blobs.get_for_download(ctx.account, ctx.blob.id)
    {:ok, blob} = Blobs.finalize_upload(ctx.blob)
    assert Blobs.get_for_download(ctx.account, blob.id)
    refute Blobs.get_for_download(ctx.reader.account, blob.id)

    legacy = Operately.BlobsFixtures.blob_fixture(%{company_id: ctx.company.id, author_id: ctx.creator.id, status: :uploaded})
    refute Blobs.get_for_download(ctx.account, legacy.id)
  end

  test "removing the last reference ends access even for the uploader", ctx do
    ctx = Factory.add_project(ctx, :project, :private, company_access_level: Binding.no_access())
    {:ok, blob} = Blobs.finalize_upload(ctx.blob)
    content = %{"type" => "doc", "content" => [%{"type" => "blob", "attrs" => %{"id" => blob.id}}]}

    assert {:ok, project} = Operately.Operations.ProjectDescriptionUpdating.run(ctx.creator, ctx.project, content)
    assert Blobs.get_for_download(ctx.reader.account, blob.id)
    refute Blobs.get_for_download(ctx.outsider.account, blob.id)

    assert {:ok, _} = Operately.Operations.ProjectDescriptionUpdating.run(ctx.creator, project, Operately.Support.RichText.rich_text("Removed"))
    refute Blobs.get_for_download(ctx.account, blob.id)
  end

  test "any readable parent grants access until that parent is deleted", ctx do
    ctx =
      ctx
      |> Factory.add_document(:doc, :hub)
      |> Factory.add_space(:shared, company_permissions: Binding.view_access())
      |> Factory.add_resource_hub(:shared_hub, :shared, :creator)
      |> Factory.attach_blob(:blob, "document", :doc)
      |> Factory.attach_blob(:blob, "resource_hub", :shared_hub)

    assert Blobs.get_for_download(ctx.outsider.account, ctx.blob.id)
    Repo.delete!(ctx.shared_hub)
    refute Blobs.get_for_download(ctx.outsider.account, ctx.blob.id)
    assert Blobs.get_for_download(ctx.reader.account, ctx.blob.id)
  end

  test "space readers can open attachments in shared document and discussion drafts", ctx do
    ctx =
      ctx
      |> Factory.add_document(:draft, :hub, state: :draft)
      |> Factory.add_messages_board(:board, :private)
      |> Factory.add_message(:discussion, :board, state: :draft)
      |> Factory.add_blob(:other)
      |> Factory.attach_blob(:blob, "document", :draft)
      |> Factory.attach_blob(:other, "message", :discussion)

    for blob <- [ctx.blob, ctx.other] do
      assert Blobs.get_for_download(ctx.reader.account, blob.id)
      refute Blobs.get_for_download(ctx.outsider.account, blob.id)
    end
  end

  test "only the author can open attachments in project check-in and discussion drafts", ctx do
    ctx =
      ctx
      |> Factory.add_project(:project, :private, company_access_level: Binding.no_access())
      |> Factory.add_project_discussion(:discussion, :project, post_as_draft: true)
      |> Factory.add_blob(:other)

    check_in = Operately.ProjectsFixtures.check_in_fixture(%{author_id: ctx.creator.id, project_id: ctx.project.id, state: :draft})

    ctx =
      ctx
      |> Map.put(:check_in, check_in)
      |> Factory.attach_blob(:blob, "project_check_in", :check_in)
      |> Factory.attach_blob(:other, "message", :discussion)

    for blob <- [ctx.blob, ctx.other] do
      assert Blobs.get_for_download(ctx.account, blob.id)
      refute Blobs.get_for_download(ctx.reader.account, blob.id)
    end
  end

  test "a historical attachment requires access to the live document", ctx do
    ctx = Factory.add_document(ctx, :doc, :hub)
    [version] = DocumentVersion.list_for_document(ctx.doc.id)
    ctx = Map.put(ctx, :version, version) |> Factory.attach_blob(:blob, "document_version", :version)
    assert Blobs.get_for_download(ctx.reader.account, ctx.blob.id)
    refute Blobs.get_for_download(ctx.outsider.account, ctx.blob.id)
    Repo.delete!(ctx.doc)
    refute Blobs.get_for_download(ctx.reader.account, ctx.blob.id)
  end

  test "comments and inline replies inherit document access", ctx do
    ctx =
      ctx
      |> Factory.add_document(:doc, :hub, content: Operately.Support.RichText.rich_text("Hello world"))
      |> Factory.preload(:doc, [:node, :resource_hub])
      |> Factory.add_comment(:comment, :doc)
      |> Factory.add_inline_thread(:thread, :doc, from: 1, to: 6, quote: "Hello")
      |> Factory.add_blob(:reply_blob)
      |> Factory.attach_blob(:blob, "comment", :comment)

    [reply] = Repo.preload(ctx.thread, :messages).messages
    ctx = Map.put(ctx, :reply, reply) |> Factory.attach_blob(:reply_blob, "comment", :reply)

    for blob <- [ctx.blob, ctx.reply_blob] do
      assert Blobs.get_for_download(ctx.reader.account, blob.id)
      refute Blobs.get_for_download(ctx.outsider.account, blob.id)
    end
  end

  test "a thread attachment requires the activity that owns the thread", ctx do
    ctx = Factory.add_goal(ctx, :goal, :private, company_access: Binding.no_access())
    activity = Repo.one!(from a in Operately.Activities.Activity, where: a.content["goal_id"] == ^ctx.goal.id)
    thread = Operately.CommentsFixtures.comment_thread_fixture(parent_id: activity.id)
    activity = activity |> change(comment_thread_id: thread.id) |> Repo.update!()
    ctx = Map.put(ctx, :thread, thread) |> Factory.attach_blob(:blob, "comment_thread", :thread)

    assert Blobs.get_for_download(ctx.reader.account, ctx.blob.id)
    refute Blobs.get_for_download(ctx.outsider.account, ctx.blob.id)

    activity |> change(comment_thread_id: nil) |> Repo.update!()
    refute Blobs.get_for_download(ctx.reader.account, ctx.blob.id)
  end

  test "template files, previews and rich text use the template's space", ctx do
    ctx =
      ctx
      |> Factory.add_project_template(:template, :private)
      |> Factory.add_project_template_task(:task, :template)
      |> Factory.add_project_template_resource_document(:doc, :template)
      |> Factory.add_blob(:other)
      |> Factory.attach_blob(:blob, "project_template_task", :task)
      |> Factory.attach_blob(:other, "project_template_document", :doc)

    file = Operately.BlobsFixtures.blob_fixture(%{company_id: ctx.company.id, author_id: ctx.creator.id, status: :uploaded})
    preview = Operately.BlobsFixtures.blob_fixture(%{company_id: ctx.company.id, author_id: ctx.creator.id, status: :uploaded})
    ctx |> Map.merge(%{file: file, preview: preview}) |> Factory.add_project_template_resource_file(:resource, :template, :file, preview_blob: :preview)

    for blob <- [file, preview, ctx.blob, ctx.other] do
      assert Blobs.get_for_download(ctx.reader.account, blob.id)
      refute Blobs.get_for_download(ctx.outsider.account, blob.id)
    end
  end

  test "only company owners can download an export package", ctx do
    {:ok, blob} = Blobs.finalize_upload(ctx.blob)
    {:ok, _} = Blobs.claim_for_attachment(ctx.creator, [blob.id])
    {:ok, _} = Operately.CompanyTransfers.create_export_run(ctx.company, ctx.account, %{status: :completed, package_blob_id: blob.id}, dispatch: false)
    assert Blobs.get_for_download(ctx.account, blob.id)
    refute Blobs.get_for_download(ctx.reader.account, blob.id)
  end
end
