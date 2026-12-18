defmodule OperatelyWeb.Api.Documents.GetRecoveryTest do
  use OperatelyWeb.TurboCase

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_resource_hub(:hub, :space, :creator)
    |> Factory.add_document(:document, :hub)
  end

  test "only the editor who saved the recovery copy can retrieve it", ctx do
    inputs = %{document_id: Paths.document_id(ctx.document)}
    assert {401, _} = query(ctx.conn, [:documents, :get_recovery], inputs)
    creator = Factory.log_in_person(ctx, :creator)
    assert {200, %{revision: revision}} = mutation(creator.conn, [:documents, :save_recovery], Map.put(inputs, :snapshot, "private"))
    recovery = Repo.get_by!(Operately.ResourceHubs.DocumentRecovery, revision: revision)
    updated_at = OperatelyWeb.Api.Serializer.serialize(recovery.updated_at)
    assert {200, %{revision: ^revision, snapshot: "private", updated_at: ^updated_at}} = query(creator.conn, [:documents, :get_recovery], inputs)

    editor = ctx |> Factory.add_space_member(:editor, :space, permissions: :edit_access) |> Factory.log_in_person(:editor)
    assert {200, %{snapshot: nil, updated_at: nil}} = query(editor.conn, [:documents, :get_recovery], inputs)
    viewer = ctx |> Factory.add_space_member(:viewer, :space, permissions: :view_access) |> Factory.log_in_person(:viewer)
    assert {403, _} = query(viewer.conn, [:documents, :get_recovery], inputs)
    assert {403, _} = query(viewer.conn, [:documents, :get_recovery], %{resource_hub_id: Paths.resource_hub_id(ctx.hub)})
  end

  test "keeps one new document per hub and separate edits for each existing document", ctx do
    ctx =
      ctx
      |> Factory.add_project(:project, :space)
      |> Factory.add_goal(:goal, :space)
      |> Factory.add_resource_hub(:project_hub, :project, :creator)
      |> Factory.add_resource_hub(:goal_hub, :goal, :creator)
      |> Factory.add_document(:other_document, :hub)
      |> Factory.log_in_person(:creator)

    copies = [
      {%{resource_hub_id: Paths.resource_hub_id(ctx.hub)}, "space"},
      {%{resource_hub_id: Paths.resource_hub_id(ctx.project_hub)}, "project"},
      {%{resource_hub_id: Paths.resource_hub_id(ctx.goal_hub)}, "goal"},
      {%{document_id: Paths.document_id(ctx.document)}, "first"},
      {%{document_id: Paths.document_id(ctx.other_document)}, "second"}
    ]

    for {inputs, snapshot} <- copies do
      assert {200, _} = mutation(ctx.conn, [:documents, :save_recovery], Map.put(inputs, :snapshot, snapshot))
    end

    for {inputs, snapshot} <- copies do
      assert {200, %{snapshot: ^snapshot}} = query(ctx.conn, [:documents, :get_recovery], inputs)
    end

    editor = ctx |> Factory.add_space_member(:editor, :space, permissions: :edit_access) |> Factory.log_in_person(:editor)
    assert {200, %{snapshot: nil}} = query(editor.conn, [:documents, :get_recovery], %{resource_hub_id: Paths.resource_hub_id(ctx.hub)})
  end
end
