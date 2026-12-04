defmodule OperatelyWeb.Api.ExternalMutations.Mutations.Spaces.ArchiveDiscussion do
  use Operately.Support.ExternalApi.MutationSpec
  use OperatelyWeb.TurboCase

  @impl true
  def mutation_name, do: "spaces/archive_discussion"

  @impl true
  def expected_status, do: 410

  @impl true
  def setup(ctx), do: Factory.setup(ctx)

  @impl true
  def inputs(_ctx), do: %{id: "invalid-discussion-id"}

  @impl true
  def assert(response, _ctx) do
    assert response.error == "Gone"
  end
end
