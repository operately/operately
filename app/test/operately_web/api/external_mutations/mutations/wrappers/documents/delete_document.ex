defmodule OperatelyWeb.Api.ExternalMutations.Mutations.Wrappers.Documents.DeleteDocument do
  use Operately.Support.ExternalApi.MutationSpec
  use OperatelyWeb.TurboCase

  @impl true
  def mutation_name, do: "documents/delete_document"

  @impl true
  def setup(ctx) do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_resource_hub(:resource_hub, :space, :creator)
    |> Factory.add_document(:document, :resource_hub)
  end

  @impl true
  def inputs(ctx) do
    %{
      document_id: Paths.document_id(ctx.document)
    }
  end

  @impl true
  def assert(response, ctx) do
    assert response.document.id == Paths.document_id(ctx.document)
    refute Repo.get(Operately.ResourceHubs.Document, ctx.document.id, with_deleted: true)
  end
end
