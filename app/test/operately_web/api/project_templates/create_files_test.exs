defmodule OperatelyWeb.Api.ProjectTemplates.CreateFilesTest do
  use OperatelyWeb.TurboCase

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

  test "creates files in their parent folder", ctx do
    assert {200, %{files: [file]}} = request(ctx, %{parent_folder_id: Paths.project_template_resource_folder_id(ctx.folder), files: [%{blob_id: ctx.blob.id, name: "Launch artwork"}]})

    node = Repo.get_by!(ResourceNode, project_template_id: ctx.template.id, type: :file)
    assert node.parent_folder_id == ctx.folder.id
    assert Repo.get_by!(ResourceFile, node_id: node.id).blob_id == ctx.blob.id
    assert file.name == "Launch artwork"
  end

  test "returns ordered files with author, blob, and optional preview data", ctx do
    ctx = ctx |> Factory.add_blob(:second_blob) |> Factory.add_blob(:preview_blob)
    for blob <- [ctx.second_blob, ctx.preview_blob], do: blob |> Blob.changeset(%{status: :uploaded}) |> Repo.update!()

    assert {200, %{files: [first, second]}} =
             request(ctx, %{
               files: [
                 %{blob_id: ctx.blob.id, name: "First"},
                 %{blob_id: ctx.second_blob.id, preview_blob_id: ctx.preview_blob.id, name: "Second"}
               ]
             })

    assert [first.name, second.name] == ["First", "Second"]
    assert first.node_id == Paths.project_template_resource_node_id(Repo.get_by!(ResourceFile, name: "First").node_id)
    assert second.node_id == Paths.project_template_resource_node_id(Repo.get_by!(ResourceFile, name: "Second").node_id)
    assert first.author.id == Paths.person_id(ctx.creator)
    assert second.author.id == Paths.person_id(ctx.creator)
    assert first.author.full_name == ctx.creator.full_name
    assert first.blob.id == Paths.blob_id(ctx.blob)
    assert first.blob.filename == ctx.blob.filename
    assert first.blob.size == ctx.blob.size
    assert first.preview_blob == nil
    assert second.blob.id == Paths.blob_id(ctx.second_blob)
    assert second.blob.filename == ctx.second_blob.filename
    assert second.blob.size == ctx.second_blob.size
    assert second.preview_blob.id == Paths.blob_id(ctx.preview_blob)
    assert second.preview_blob.filename == ctx.preview_blob.filename
    assert second.preview_blob.size == ctx.preview_blob.size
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
    refute Repo.get_by(ResourceFile, name: "Unavailable second")
    assert Repo.reload!(ctx.existing.node).position == 0
    assert Enum.count(Repo.all(ResourceNode), &(&1.project_template_id == ctx.template.id and &1.type == :file)) == 1
  end

  test "rejects a preview blob owned by another company", ctx do
    other_company = Operately.CompaniesFixtures.company_fixture(%{company_name: "Preview owner"})
    other_person = Operately.PeopleFixtures.person_fixture(%{company_id: other_company.id})
    preview = Operately.BlobsFixtures.blob_fixture(%{company_id: other_company.id, author_id: other_person.id, status: :uploaded})

    assert {400, _} = request(ctx, %{files: [%{blob_id: ctx.blob.id, preview_blob_id: preview.id, name: "Foreign preview"}]})
    refute Repo.get_by(ResourceFile, name: "Foreign preview")
  end

  test "rejects a blob or parent folder from another company or template", ctx do
    other_company = Operately.CompaniesFixtures.company_fixture(%{company_name: "Other company"})
    other_person = Operately.PeopleFixtures.person_fixture(%{company_id: other_company.id})
    other_blob = Operately.BlobsFixtures.blob_fixture(%{company_id: other_company.id, author_id: other_person.id, status: :uploaded})

    assert {400, _} = request(ctx, %{files: [%{blob_id: other_blob.id, name: "Foreign file"}]})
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
