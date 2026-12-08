defmodule OperatelyWeb.Api.ExternalMutations.Mutations.Wrappers.Documents.DeleteFolder do
  use Operately.Support.ExternalApi.MutationSpec
  use OperatelyWeb.TurboCase

  @impl true
  def mutation_name, do: "documents/delete_folder"

  @impl true
  def setup(ctx) do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_resource_hub(:resource_hub, :space, :creator)
    |> Factory.add_folder(:folder, :resource_hub)
    |> Factory.add_document(:document, :resource_hub, folder: :folder)
  end

  @impl true
  def inputs(ctx) do
    %{
      folder_id: Paths.folder_id(ctx.folder)
    }
  end

  @impl true
  def assert(response, ctx) do
    assert response.success
    refute Repo.reload(ctx.folder, with_deleted: true)
    refute Repo.reload(ctx.document)
  end
end
