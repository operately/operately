defmodule OperatelyWeb.Mcp.Tools.DocsAndFiles.DeleteFolderTest do
  use Operately.DataCase, async: true

  alias Operately.ResourceHubs.{Document, Folder}
  alias Operately.Support.Factory
  alias OperatelyWeb.Mcp.Tools.DocsAndFiles.DeleteFolder
  alias OperatelyWeb.Mcp.ToolConnHelper
  alias OperatelyWeb.Paths

  test "call/2 permanently deletes a folder and its contents" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.fetch_default_resource_hub(:hub, :space)
      |> Factory.add_folder(:folder, :hub)
      |> Factory.add_document(:document, :hub, folder: :folder)

    assert {:ok, %{success: true}} =
             DeleteFolder.call(ToolConnHelper.conn(ctx), %{
               "folder_id" => Paths.folder_id(ctx.folder)
             })

    refute Operately.Repo.get(Folder, ctx.folder.id, with_deleted: true)
    refute Operately.Repo.get(Document, ctx.document.id, with_deleted: true)
  end

  test "returns invalid_arguments for a malformed folder id" do
    ctx = Factory.setup(%{})

    assert {:error, :invalid_arguments} =
             DeleteFolder.call(ToolConnHelper.conn(ctx), %{
               "folder_id" => "definitely-not-a-valid-operately-id-%%%"
             })
  end
end
