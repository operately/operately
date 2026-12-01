defmodule OperatelyWeb.Api.ExternalQueries.Queries.Goals.GetDiscussion do
  use Operately.Support.ExternalApi.QuerySpec

  alias Operately.Support.Factory
  alias OperatelyWeb.Paths

  def query_name, do: "goals/get_discussion"

  @impl true
  def setup(ctx) do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_goal(:goal, :space)
    |> Factory.add_goal_discussion(:discussion, :goal)
  end

  @impl true
  def inputs(ctx) do
    %{id: Paths.message_id(ctx.discussion)}
  end

  @impl true
  def assert(res, ctx) do
    assert res.discussion.id == Paths.message_id(ctx.discussion)
    assert Jason.decode!(res.discussion.body) == Operately.Repo.reload!(ctx.discussion).body
  end
end
