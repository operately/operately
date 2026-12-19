defmodule Operately.Operations.ResourceHubDocumentRecoverySavingTest do
  use Operately.DataCase

  alias Ecto.Adapters.SQL.Sandbox
  alias Operately.Operations.ResourceHubDocumentRecoverySaving
  alias Operately.ResourceHubs.DocumentRecovery

  test "two tabs cannot both create the first recovery copy" do
    Sandbox.unboxed_run(Repo, fn ->
      ctx = Factory.setup(%{}) |> Factory.add_space(:space) |> Factory.add_resource_hub(:hub, :space, :creator)
      parent = self()

      try do
        {:ok, second} =
          Repo.transaction(fn ->
            assert {:ok, _} = ResourceHubDocumentRecoverySaving.run(ctx.creator, ctx.hub, nil, "first")

            second =
              Task.async(fn ->
                Sandbox.unboxed_run(Repo, fn ->
                  send(parent, :saving)
                  ResourceHubDocumentRecoverySaving.run(ctx.creator, ctx.hub, nil, "second")
                end)
              end)

            assert_receive :saving, 2_000
            assert Task.yield(second, 100) == nil
            second
          end)

        assert Task.await(second) == {:error, :stale_revision}
        assert Repo.get_by!(DocumentRecovery, person_id: ctx.creator.id, resource_hub_id: ctx.hub.id).snapshot == "first"
      after
        Repo.delete!(ctx.company)
        Repo.delete!(ctx.account)
      end
    end)
  end
end
