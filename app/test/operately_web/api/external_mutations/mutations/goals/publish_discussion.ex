defmodule OperatelyWeb.Api.ExternalMutations.Mutations.Goals.PublishDiscussion do
  use Operately.Support.ExternalApi.MutationSpec
  use OperatelyWeb.TurboCase

  @impl true
  def mutation_name, do: "goals/publish_discussion"

  @impl true
  def setup(ctx) do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_goal(:goal, :space)
    |> Factory.add_goal_discussion(:discussion, :goal, post_as_draft: true)
  end

  @impl true
  def inputs(ctx), do: %{id: Paths.message_id(ctx.discussion)}

  @impl true
  def assert(response, ctx) do
    assert response.discussion.id == Paths.message_id(ctx.discussion)
    assert response.discussion.state == "published"
  end
end
