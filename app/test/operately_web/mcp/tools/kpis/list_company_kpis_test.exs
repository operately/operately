defmodule OperatelyWeb.Mcp.Tools.Kpis.ListCompanyKpisTest do
  use Operately.DataCase, async: true

  import Operately.KpisFixtures
  alias Operately.Support.Factory
  alias OperatelyWeb.Mcp.ToolConnHelper
  alias OperatelyWeb.Mcp.Tools.Kpis.ListCompanyKpis
  alias OperatelyWeb.Paths

  test "adapts space and goal filters in the authenticated company" do
    ctx = %{} |> Factory.setup() |> Factory.add_space(:space) |> Factory.add_goal(:goal, :space)
    kpi = kpi_fixture(ctx.creator, space_id: ctx.space.id)
    Factory.add_goal_target(ctx, :target, :goal, kpi_id: kpi.id, baseline_period: ~D[2026-11-01])

    arguments = %{"space_id" => Paths.space_id(ctx.space), "active_goal_id" => Paths.goal_id(ctx.goal), "limit" => 1}
    assert {:ok, %{kpis: [row], total_count: 1}} = ListCompanyKpis.call(ToolConnHelper.conn(ctx), arguments)
    assert row.kpi.id == Paths.kpi_id(kpi)

    other = %{} |> Factory.setup() |> ToolConnHelper.conn()
    assert {:ok, %{kpis: [], total_count: 0}} = ListCompanyKpis.call(other, arguments)
    assert {:error, :invalid_arguments} = ListCompanyKpis.call(other, %{"active_goal_id" => "invalid-%%"})
  end
end
