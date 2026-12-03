defmodule OperatelyWeb.Api.Goals.UpdateTargetTest do
  use OperatelyWeb.TurboCase
  import Operately.KpisFixtures
  alias Operately.Access.Binding

  setup ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:planning)
      |> Factory.add_space(:metrics, company_permissions: Binding.no_access())
      |> Factory.add_company_member(:editor)
      |> Factory.add_goal(:goal, :planning, champion: :editor)
      |> Factory.log_in_person(:creator)

    kpi = kpi_fixture(ctx.creator, space_id: ctx.metrics.id, unit: "teams")
    ctx = Factory.add_goal_target(ctx, :target, :goal, kpi_id: kpi.id, baseline_period: ~D[2026-10-05], from: 120, to: 144, value: 128, unit: "teams")
    inputs = %{goal_id: Paths.goal_id(ctx.goal), target_id: Paths.target_id(ctx.target)}
    Map.merge(ctx, %{kpi: kpi, inputs: inputs})
  end

  test "edits the objective using the saved baseline and only replaces it when a reading is selected", ctx do
    ctx = Factory.add_api_token(ctx, :token, :creator, read_only: false)
    assert {200, _} = external_mutation(Phoenix.ConnTest.build_conn(), ctx.token, "goals/update_target", Map.put(ctx.inputs, :percentage_change, -10))
    assert %{from: 120.0, to: 108.0, value: 128.0} = Repo.reload!(ctx.target)

    entry = kpi_entry_fixture(ctx.creator, ctx.kpi, value: 100, period: ~D[2026-11-01])
    assert {200, _} = mutation(ctx.conn, [:goals, :update_target], Map.merge(ctx.inputs, %{baseline_entry_id: Paths.kpi_entry_id(entry), target_value: 125}))
    assert %{from: 100.0, to: 125.0, baseline_period: ~D[2026-11-01]} = Repo.reload!(ctx.target)
  end

  test "accepts the web editor's saved baseline and unit when updating a measured target", ctx do
    inputs = Map.merge(ctx.inputs, %{name: "Growth", start_value: 120, target_value: 150, unit: "teams"})
    assert {200, _} = mutation(ctx.conn, [:goals, :update_target], inputs)
    assert %{name: "Growth", from: 120.0, to: 150.0, value: 128.0, unit: "teams"} = Repo.reload!(ctx.target)
  end

  test "guards measured targets when the caller changes baseline fields or lacks source access", ctx do
    assert {400, _} = mutation(ctx.conn, [:goals, :update_target], Map.put(ctx.inputs, :start_value, 110))
    assert {400, _} = mutation(ctx.conn, [:goals, :update_target], Map.put(ctx.inputs, :unit, "people"))
    assert {400, _} = mutation(ctx.conn, [:goals, :update_target], Map.put(ctx.inputs, :target_value, 120))
    conn = Factory.log_in_person(ctx, :editor).conn
    assert {404, _} = mutation(conn, [:goals, :update_target], Map.put(ctx.inputs, :target_value, 150))
    assert {404, _} = mutation(conn, [:goals, :delete_target], ctx.inputs)
    assert {400, _} = mutation(ctx.conn, [:goals, :update_target_value], Map.put(ctx.inputs, :value, 10))
    assert Repo.reload!(ctx.target) == ctx.target
  end
end
