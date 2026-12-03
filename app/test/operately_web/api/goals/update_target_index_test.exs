defmodule OperatelyWeb.Api.Goals.UpdateTargetIndexTest do
  use OperatelyWeb.TurboCase
  alias Operately.Access.Binding

  test "reorders visible targets around a hidden KPI target", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:metrics, company_permissions: Binding.no_access())
      |> Factory.add_space(:planning)
      |> Factory.add_company_member(:editor)
      |> Factory.add_goal(:goal, :planning, champion: :editor, targets: [])
      |> Factory.add_goal_target(:first, :goal, index: 1)
      |> Factory.add_goal_target(:last, :goal, index: 3)
      |> Factory.log_in_person(:editor)

    kpi = Operately.KpisFixtures.kpi_fixture(ctx.creator, space_id: ctx.metrics.id)
    ctx = Factory.add_goal_target(ctx, :hidden, :goal, kpi_id: kpi.id, baseline_period: ~D[2026-10-05], index: 2)
    inputs = %{goal_id: Paths.goal_id(ctx.goal), target_id: Paths.target_id(ctx.first), index: 1}
    assert {200, _} = mutation(ctx.conn, [:goals, :update_target_index], inputs)
    assert Enum.map(Operately.Goals.list_targets(ctx.goal.id), & &1.id) == [ctx.last.id, ctx.hidden.id, ctx.first.id]
    assert {404, _} = mutation(ctx.conn, [:goals, :update_target_index], %{inputs | target_id: Paths.target_id(ctx.hidden)})
  end
end
