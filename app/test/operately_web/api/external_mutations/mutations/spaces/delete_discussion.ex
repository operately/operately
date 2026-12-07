defmodule OperatelyWeb.Api.ExternalMutations.Mutations.Spaces.DeleteDiscussion do
  use Operately.Support.ExternalApi.MutationSpec
  use OperatelyWeb.TurboCase

  @impl true
  def mutation_name, do: "spaces/delete_discussion"

  @impl true
  def setup(ctx) do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_messages_board(:messages_board, :space)
    |> Factory.add_message(:message, :messages_board)
  end

  @impl true
  def inputs(ctx) do
    %{
      id: Paths.message_id(ctx.message)
    }
  end

  @impl true
  def assert(_response, ctx) do
    refute Repo.reload(ctx.message)
  end
end
