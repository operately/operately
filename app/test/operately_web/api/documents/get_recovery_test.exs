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

  test "new documents are scoped to the selected hub and folder", ctx do
    ctx =
      ctx
      |> Factory.add_folder(:folder, :hub)
      |> Factory.add_resource_hub(:other_hub, :space, :creator)
      |> Factory.log_in_person(:creator)

    root = %{resource_hub_id: Paths.resource_hub_id(ctx.hub)}
    folder = Map.put(root, :folder_id, Paths.folder_id(ctx.folder))
    assert {200, _} = mutation(ctx.conn, [:documents, :save_recovery], Map.put(folder, :snapshot, "new"))
    assert {200, _} = mutation(ctx.conn, [:documents, :save_recovery], Map.put(root, :snapshot, "root"))
    assert {200, %{snapshot: "new"}} = query(ctx.conn, [:documents, :get_recovery], folder)
    assert {200, %{snapshot: "root"}} = query(ctx.conn, [:documents, :get_recovery], root)
    assert {404, _} = query(ctx.conn, [:documents, :get_recovery], %{folder | resource_hub_id: Paths.resource_hub_id(ctx.other_hub)})
  end
end
