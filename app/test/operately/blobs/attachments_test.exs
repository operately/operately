defmodule Operately.Blobs.AttachmentsTest do
  use Operately.DataCase

  alias Ecto.Adapters.SQL.Sandbox
  alias Operately.Blobs.Attachment
  alias Operately.Operations.ProjectDescriptionUpdating

  setup :setup_project

  # A sandboxed company can block the unboxed insert if both pick the same short ID.
  defp setup_project(%{unboxed: true}), do: :ok

  defp setup_project(_ctx) do
    Factory.setup(%{})
    |> Factory.add_space(:space)
    |> Factory.add_project(:project, :space)
    |> Factory.add_blob(:blob)
  end

  test "saving rich text without tracking fails even when it contains no files", ctx do
    changeset = Operately.Projects.Project.changeset(ctx.project, %{})

    assert_raise RuntimeError, ~r/projects.description.*Attachments.track/, fn ->
      changeset
      |> Ecto.Changeset.put_change(:description, Operately.Support.RichText.rich_text("New description"))
      |> Repo.update!()
    end
  end

  test "another editor can retain an attachment until the last occurrence is removed", ctx do
    ctx = Factory.add_company_member(ctx, :editor)
    {:ok, blob} = Operately.Blobs.finalize_upload(ctx.blob)
    assert {:ok, project} = edit(ctx.creator, ctx.project, [blob, blob])
    assert Repo.reload!(blob).attachment_state == :claimed
    assert [link] = Repo.all(from a in Attachment, where: a.blob_id == ^blob.id)
    assert link.resource_id == project.id

    assert {:ok, project} = edit(ctx.editor, project, [blob])
    assert Repo.get(Attachment, link.id)
    assert {:ok, project} = edit(ctx.editor, project, [])
    refute Repo.get(Attachment, link.id)
    assert {:error, _} = edit(ctx.creator, project, [blob])
  end

  test "rejects incomplete and other people's uploads without claiming the valid ones", ctx do
    assert {:error, _} = edit(ctx.creator, ctx.project, [ctx.blob])
    ctx = ctx |> Factory.add_company_member(:editor) |> Factory.add_blob(:other, :editor)
    {:ok, blob} = Operately.Blobs.finalize_upload(ctx.blob)
    {:ok, other} = Operately.Blobs.finalize_upload(ctx.other)
    assert {:error, _} = edit(ctx.creator, ctx.project, [blob, other])
    assert Repo.reload!(blob).attachment_state == :fresh
    assert Repo.reload!(ctx.project).description == ctx.project.description
  end

  test "legacy references survive edits without becoming verified and cannot be added back", ctx do
    blob = ctx.blob |> Ecto.Changeset.change(status: :uploaded, attachment_state: :legacy) |> Repo.update!()
    existing = ctx.project |> Ecto.Changeset.change(description: content([blob])) |> Repo.update!()
    assert {:ok, edited} = edit(ctx.creator, existing, [blob, blob])
    refute Repo.get_by(Attachment, blob_id: blob.id)
    assert {:ok, _} = edit(ctx.creator, edited, [])
    assert {:error, :not_found} = edit(ctx.creator, existing, [blob, blob])
    assert Repo.reload!(blob).attachment_state == :legacy
  end

  test "a blob node must identify the same file in its ID and displayed URL", ctx do
    {:ok, blob} = Operately.Blobs.finalize_upload(ctx.blob)
    node = %{"type" => "blob", "attrs" => %{"id" => blob.id, "src" => "/blobs/#{Ecto.UUID.generate()}"}}
    assert {:error, :not_found} = ProjectDescriptionUpdating.run(ctx.creator, ctx.project, %{"type" => "doc", "content" => [node]})
    assert Repo.reload!(blob).attachment_state == :fresh
  end

  test "rolling back the resource write rolls back its claim", ctx do
    {:ok, blob} = Operately.Blobs.finalize_upload(ctx.blob)

    assert {:error, :cancel} =
             Repo.transaction(fn ->
               assert {:ok, _} = edit(ctx.creator, ctx.project, [blob])
               Repo.rollback(:cancel)
             end)

    assert Repo.reload!(blob).attachment_state == :fresh
    refute Repo.get_by(Attachment, blob_id: blob.id)
  end

  @tag :unboxed
  test "only one writer can claim the same upload" do
    Sandbox.unboxed_run(Repo, fn ->
      ctx = committed_projects()
      {:ok, blob} = Operately.Blobs.finalize_upload(ctx.upload)
      parent = self()

      first =
        Task.async(fn ->
          Sandbox.unboxed_run(Repo, fn ->
            Repo.transaction(fn ->
              assert {:ok, _} = edit(ctx.creator, ctx.first, [blob])
              send(parent, :claimed)

              receive do
                :commit -> :done
              after
                5_000 -> Repo.rollback(:timeout)
              end
            end)
          end)
        end)

      assert_receive :claimed, 2_000

      second =
        Task.async(fn ->
          Sandbox.unboxed_run(Repo, fn ->
            send(parent, :claiming)
            edit(ctx.creator, ctx.second, [blob])
          end)
        end)

      assert_receive :claiming, 2_000
      assert Task.yield(second, 100) == nil
      send(first.pid, :commit)
      assert {:ok, :done} = Task.await(first)
      assert {:error, _} = Task.await(second)
      assert Repo.get_by!(Attachment, blob_id: blob.id).resource_id == ctx.first.id
    end)
  end

  defp committed_projects do
    {:ok, ctx} =
      Repo.transaction(fn ->
        Factory.setup(%{})
        |> Factory.add_space(:space)
        |> Factory.add_project(:first, :space)
        |> Factory.add_project(:second, :space)
        |> Factory.add_blob(:upload)
      end)

    on_exit(fn ->
      Sandbox.unboxed_run(Repo, fn ->
        Repo.delete!(ctx.upload)
        Repo.delete!(ctx.company)
        Repo.delete!(ctx.account)

        list_ids = [ctx.first.subscription_list_id, ctx.second.subscription_list_id]
        Repo.delete_all(from s in Operately.Notifications.SubscriptionList, where: s.id in ^list_ids)
      end)
    end)

    ctx
  end

  defp edit(person, project, blobs) do
    ProjectDescriptionUpdating.run(person, project, content(blobs))
  end

  defp content(blobs) do
    %{"type" => "doc", "content" => Enum.map(blobs, &%{"type" => "blob", "attrs" => %{"id" => &1.id}})}
  end
end
