defmodule OperatelyWeb.Api.Documents.SaveRecoveryTest do
  use OperatelyWeb.TurboCase

  alias Operately.ResourceHubs.Document

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_resource_hub(:hub, :space, :creator)
    |> Factory.add_document(:document, :hub, state: :published)
  end

  test "requires authentication and edit permission", ctx do
    assert {401, _} = save(ctx)
    viewer = ctx |> Factory.add_space_member(:viewer, :space, permissions: :view_access) |> Factory.log_in_person(:viewer)
    assert {403, _} = save(viewer)
    assert {403, _} = save(viewer, %{document_id: nil, resource_hub_id: Paths.resource_hub_id(ctx.hub)})
  end

  test "rejects ambiguous destinations and folders outside the requested hub", ctx do
    ctx =
      ctx
      |> Factory.add_resource_hub(:other_hub, :space, :creator)
      |> Factory.add_folder(:folder, :other_hub)
      |> Factory.log_in_person(:creator)

    hub_id = Paths.resource_hub_id(ctx.hub)
    assert {400, _} = save(ctx, %{resource_hub_id: hub_id})
    assert {404, _} = save(ctx, %{document_id: nil, resource_hub_id: hub_id, folder_id: Paths.folder_id(ctx.folder)})
  end

  test "autosaving neither publishes nor creates versions or activities", ctx do
    ctx = Factory.log_in_person(ctx, :creator)
    count = Repo.aggregate(Operately.Activities.Activity, :count)
    assert {200, %{revision: revision}} = save(ctx)
    assert is_binary(revision)
    assert Repo.aggregate(Operately.Activities.Activity, :count) == count
    current = Repo.get!(Document, ctx.document.id)
    assert current.current_version == ctx.document.current_version
    assert current.content == ctx.document.content
    assert current.name == ctx.document.name
  end

  test "stale tabs cannot overwrite or delete newer edits", ctx do
    ctx = Factory.log_in_person(ctx, :creator)
    assert {200, %{revision: first}} = save(ctx)
    assert {200, %{revision: second}} = save(ctx, %{revision: first, snapshot: "later"})
    refute first == second
    assert {400, _} = save(ctx)
    assert {400, %{details: %{reason: "stale_revision"}}} = save(ctx, %{revision: first})
    assert {400, _} = save(ctx, %{revision: first, snapshot: nil})
    assert {200, %{revision: nil}} = save(ctx, %{revision: second, snapshot: nil})
    assert {200, _} = save(ctx)
  end

  defp save(ctx, params \\ %{}) do
    inputs = %{document_id: Paths.document_id(ctx.document), snapshot: "private"}
    mutation(ctx.conn, [:documents, :save_recovery], Map.merge(inputs, params))
  end
end
