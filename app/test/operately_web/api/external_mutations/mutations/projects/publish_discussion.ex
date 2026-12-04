defmodule OperatelyWeb.Api.ExternalMutations.Mutations.Projects.Discussions.Publish do
  use Operately.Support.ExternalApi.MutationSpec
  use OperatelyWeb.TurboCase

  @impl true
  def mutation_name, do: "projects/publish_discussion"

  @impl true
  def setup(ctx) do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_project(:project, :space)
    |> Factory.add_project_discussion(:discussion, :project, post_as_draft: true)
  end

  @impl true
  def inputs(ctx), do: %{id: Paths.message_id(ctx.discussion)}

  @impl true
  def assert(response, ctx) do
    assert response.discussion.id == Paths.message_id(ctx.discussion)
    assert response.discussion.state == "published"
  end
end
