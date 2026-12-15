defmodule OperatelyWeb.Api.ProjectTemplates.CreateFilesTest do
  use OperatelyWeb.TurboCase
  import Ecto.Query, only: [from: 2]

  alias Operately.Blobs.Blob
  alias Operately.ProjectTemplates.{ProjectTemplate, ResourceFile, ResourceNode}
  alias OperatelyWeb.Paths

  @permissions_table [
    %{permissions: :view_access, expected: 403},
    %{permissions: :comment_access, expected: 403},
    %{permissions: :edit_access, expected: 200},
    %{permissions: :full_access, expected: 200}
  ]

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_project_template(:template, :space)
    |> Factory.add_project_template(:other_template, :space)
    |> Factory.add_project_template_resource_folder(:folder, :template)
    |> Factory.add_project_template_resource_folder(:other_folder, :other_template)
    |> Factory.add_blob(:blob)
    |> then(fn ctx -> %{ctx | blob: ctx.blob |> Blob.changeset(%{status: :uploaded}) |> Repo.update!()} end)
    |> Factory.log_in_person(:creator)
  end

  test "creates files in their parent folder and returns them in input order", ctx do
    ctx = ctx |> Factory.add_blob(:second_blob) |> Factory.add_blob(:preview)
    {:ok, second_blob} = Operately.Blobs.finalize_upload(ctx.second_blob)
    {:ok, preview} = Operately.Blobs.finalize_upload(ctx.preview)

    assert {200, %{files: [first, second]}} =
             request(ctx, %{
               parent_folder_id: Paths.project_template_resource_folder_id(ctx.folder),
               files: [
                 %{blob_id: ctx.blob.id, name: "First"},
                 %{blob_id: second_blob.id, preview_blob_id: preview.id, name: "Second"}
               ]
             })

    nodes = Repo.all(from n in ResourceNode, where: n.parent_folder_id == ^ctx.folder.id and n.type == :file, order_by: [desc: n.position])
    assert Enum.map(nodes, &Paths.project_template_resource_node_id/1) == [first.node_id, second.node_id]
    assert [first.name, second.name] == ["First", "Second"]
    assert first.author.id == Paths.person_id(ctx.creator)
    assert first.blob.id == Paths.blob_id(ctx.blob)
    assert first.preview_blob == nil
    assert second.blob.id == Paths.blob_id(second_blob)
    assert second.preview_blob.id == Paths.blob_id(preview)
  end

  test "rolls back earlier files and sibling positions when a later upload is unavailable", ctx do
    ctx = ctx |> Factory.add_blob(:pending_blob) |> Factory.add_project_template_resource_file(:existing, :template, :blob, position: 0)

    assert {400, _} =
             request(ctx, %{
               files: [
                 %{blob_id: ctx.blob.id, name: "Valid first"},
                 %{blob_id: ctx.pending_blob.id, name: "Unavailable second"}
               ]
             })

    refute Repo.get_by(ResourceFile, name: "Valid first")
    assert Repo.reload!(ctx.existing.node).position == 0
    assert Repo.aggregate(from(n in ResourceNode, where: n.project_template_id == ^ctx.template.id and n.type == :file), :count) == 1
  end

  test "cannot reuse an upload or claim another member's upload", ctx do
    ctx = ctx |> Factory.add_company_member(:other) |> Factory.add_blob(:other_blob, :other)
    {:ok, _} = Operately.Blobs.finalize_upload(ctx.other_blob)
    assert {400, _} = request(%{ctx | blob: ctx.other_blob})
    assert {200, _} = request(ctx)
    assert {400, _} = request(ctx)
  end

  test "rejects foreign uploads, previews, and parent folders", ctx do
    other_company = Operately.CompaniesFixtures.company_fixture(%{company_name: "Other company"})
    other_person = Operately.PeopleFixtures.person_fixture(%{company_id: other_company.id})
    other_blob = Operately.BlobsFixtures.blob_fixture(%{company_id: other_company.id, author_id: other_person.id, status: :uploaded})

    assert {400, _} = request(ctx, %{files: [%{blob_id: other_blob.id, name: "Foreign file"}]})
    assert {400, _} = request(ctx, %{files: [%{blob_id: ctx.blob.id, preview_blob_id: other_blob.id, name: "Foreign preview"}]})
    assert {404, _} = request(ctx, %{parent_folder_id: Paths.project_template_resource_folder_id(ctx.other_folder)})
  end

  test "requires authentication", ctx do
    assert {401, _} = request(%{ctx | conn: Phoenix.ConnTest.build_conn()})
  end

  test "rejects archived templates", ctx do
    template = ctx.template |> ProjectTemplate.changeset(%{archived_at: DateTime.utc_now()}) |> Repo.update!()
    assert {403, _} = request(%{ctx | template: template})
  end

  test "rejects writes in company read-only mode", ctx do
    %{company_id: ctx.company.id, access_state: :read_only}
    |> Operately.Billing.CompanyBillingAccount.changeset()
    |> Repo.insert!()

    assert {403, _} = request(ctx)
  end

  tabletest @permissions_table do
    test "returns #{@test.expected} for #{@test.permissions}", ctx do
      ctx = ctx |> Factory.add_space_member(:requester, :space, permissions: @test.permissions) |> Factory.log_in_person(:requester)

      ctx = Factory.add_blob(ctx, :blob, :requester)
      {:ok, _} = Operately.Blobs.finalize_upload(ctx.blob)
      assert {code, _} = request(ctx)
      assert code == @test.expected
    end
  end

  defp request(ctx, attrs \\ %{}) do
    mutation(
      ctx.conn,
      [:project_templates, :create_files],
      Map.merge(%{template_id: Paths.project_template_id(ctx.template), files: [%{blob_id: ctx.blob.id, name: "File"}]}, attrs)
    )
  end
end
