defmodule OperatelyWeb.Api.ExternalMutations.Mutations.Goals.DiscardDiscussion do
  use Operately.Support.ExternalApi.MutationSpec
  use OperatelyWeb.TurboCase

  @impl true
  def mutation_name, do: "goals/discard_discussion"

  @impl true
  def setup(ctx) do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_goal(:goal, :space)
    |> Factory.add_goal_discussion(:discussion, :goal, scheduled_at: Operately.Time.days_from_now(1))
  end

  @impl true
  def inputs(ctx), do: %{id: Paths.message_id(ctx.discussion)}

  @impl true
  def assert(response, ctx) do
    assert response == %{}
    refute Repo.reload(ctx.discussion)
  end
end
