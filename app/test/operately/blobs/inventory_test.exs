defmodule Operately.Blobs.InventoryTest do
  use Operately.DataCase

  alias Operately.Blobs.Inventory
  alias Operately.ResourceHubs.DocumentVersion

  test "counts distinct parents across direct fields, rich text and history without changing records" do
    ctx = Factory.setup(%{}) |> Factory.add_space(:space) |> Factory.add_resource_hub(:hub, :space, :creator)
    before = inventory()

    ctx =
      ctx
      |> Factory.add_blob(:historical)
      |> Factory.add_blob(:shared)
      |> Factory.add_blob(:package)
      |> Factory.add_blob(:unused)
      |> Factory.add_file(:file, :hub)

    {:ok, _} = Operately.CompanyTransfers.create_export_run(ctx.company, ctx.account, %{package_blob_id: ctx.package.id}, dispatch: false)
    missing = Ecto.UUID.generate()
    ctx = Factory.add_document(ctx, :document, :hub, content: content([ctx.shared.id, missing]))
    version = DocumentVersion.get_by_document_and_number(ctx.document.id, 1)

    version
    |> change(content: content([ctx.shared.id, ctx.historical.id, ctx.historical.id, missing]))
    |> Repo.update!()

    expected = %{single: before.single + 3, shared: before.shared + 1, missing: before.missing + 1, unreferenced: before.unreferenced + 1}
    assert inventory() == expected
    assert inventory() == expected
    assert Repo.aggregate("blob_attachments", :count) == 0
  end

  defp inventory do
    {:ok, counts} = Repo.transaction(&Inventory.count_references/0)
    counts
  end

  defp content(ids) do
    nodes = Enum.map(ids, fn id -> %{"type" => "blob", "attrs" => %{"src" => "/blobs/#{id}"}} end)
    %{"type" => "doc", "content" => nodes}
  end
end
