defmodule Operately.Data.Change120OrderResourceHubsTest do
  use Operately.DataCase
  import Ecto.Query
  alias Operately.ResourceHubs.ResourceHub
  alias Operately.Data.Change120OrderResourceHubs

  @older_timestamp ~N[2020-01-01 00:00:00]
  @later_timestamp ~N[2020-01-02 00:00:00]

  setup do
    Repo.query!("ALTER TABLE resource_hubs ALTER COLUMN position DROP NOT NULL")
    :ok
  end

  test "backfills stable positions in disabled spaces and preserves them on reruns" do
    ctx =
      Factory.setup(%{})
      |> Factory.add_space(:space)
      |> Factory.set_space_tools(:space, resource_hub_enabled: false)
      |> Factory.fetch_default_resource_hub(:first, :space)
      |> Factory.add_resource_hub(:second, :space, :creator)

    seed_hubs([ctx.first, ctx.second], nil, @older_timestamp)
    ids = [ctx.first.id, ctx.second.id]

    Change120OrderResourceHubs.run()

    ordered = Repo.all(from(h in ResourceHub, where: h.id in ^ids, order_by: h.position))
    assert Enum.map(ordered, & &1.id) == Enum.sort(ids)
    assert Enum.map(ordered, & &1.position) == [0, 1]

    Change120OrderResourceHubs.run()

    assert Enum.map(ordered, & &1.position) == Enum.map(ordered, &Repo.reload!(&1).position)
    assert Repo.reload!(ctx.space).default_resource_hub_id == ctx.first.id
  end

  test "backfills one or several missing positions in one statement and updates only those hubs" do
    ctx =
      Factory.setup(%{})
      |> Factory.add_space(:first_space)
      |> Factory.fetch_default_resource_hub(:first_assigned, :first_space)
      |> Factory.add_resource_hub(:first_missing, :first_space, :creator)
      |> Factory.add_space(:second_space)
      |> Factory.fetch_default_resource_hub(:second_assigned, :second_space)
      |> Factory.add_resource_hub(:second_missing, :second_space, :creator)
      |> Factory.add_project(:project, :first_space)
      |> Factory.fetch_default_project_resource_hub(:project_hub, :project)
      |> Factory.add_goal(:goal, :second_space)
      |> Factory.fetch_default_goal_resource_hub(:goal_hub, :goal)

    seed_hubs([ctx.first_assigned], 42, @older_timestamp)
    seed_hubs([ctx.first_missing], nil, @later_timestamp)

    single_queries = capture_backfill_queries()

    first_hub = Repo.reload!(ctx.first_missing)
    assert first_hub.position == 1
    assert NaiveDateTime.compare(first_hub.updated_at, @older_timestamp) == :gt

    seed_hubs([ctx.second_assigned], 17, @later_timestamp)
    missing = [ctx.second_missing, ctx.project_hub, ctx.goal_hub]
    seed_hubs(missing, nil, @older_timestamp)

    batch_queries = capture_backfill_queries()

    filled = Enum.map(missing, &Repo.reload!/1)
    assert Enum.map(filled, & &1.position) == [0, 0, 0]
    assert Enum.all?(filled, &(NaiveDateTime.compare(&1.updated_at, @older_timestamp) == :gt))

    assigned = Enum.map([ctx.first_assigned, ctx.second_assigned], &Repo.reload!/1)
    assert Enum.map(assigned, &{&1.position, &1.updated_at}) == [{42, @older_timestamp}, {17, @older_timestamp}]

    assert {length(single_queries), length(batch_queries)} == {1, 1}

    assert :ok = Change120OrderResourceHubs.run()

    hubs = [first_hub | filled ++ assigned]
    assert Enum.map(hubs, &Repo.reload!/1) == hubs
  end

  defp seed_hubs(hubs, position, inserted_at) do
    ids = Enum.map(hubs, & &1.id)
    from(h in ResourceHub, where: h.id in ^ids) |> Repo.update_all(set: [position: position, inserted_at: inserted_at, updated_at: @older_timestamp])
  end

  defp capture_backfill_queries do
    handler_id = {__MODULE__, make_ref()}
    caller = self()

    :ok =
      :telemetry.attach(
        handler_id,
        [:operately, :repo, :query],
        fn _, _, metadata, _ ->
          if self() == caller, do: send(caller, {handler_id, metadata.query})
        end,
        nil
      )

    try do
      assert :ok = Change120OrderResourceHubs.run()
    after
      :telemetry.detach(handler_id)
    end

    collect_queries(handler_id)
  end

  defp collect_queries(handler_id) do
    receive do
      {^handler_id, query} -> [query | collect_queries(handler_id)]
    after
      0 -> []
    end
  end
end
