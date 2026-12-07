defmodule OperatelyWeb.Api.Kpis.ListCompanyKpisTest do
  use OperatelyWeb.TurboCase

  import Operately.KpisFixtures
  alias Operately.Access.Binding

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:sales, name: "Sales", company_permissions: Binding.view_access())
    |> Factory.add_space(:private, company_permissions: Binding.no_access())
    |> Factory.add_company_member(:viewer)
    |> Factory.log_in_person(:viewer)
  end

  test "counts only visible KPIs and explicit company pins across pages", ctx do
    ctx = Factory.add_space(ctx, :support, name: "Support", company_permissions: Binding.view_access())
    adoption = kpi_fixture(ctx.creator, space_id: ctx.support.id, name: "Adoption")
    kpi_entry_fixture(ctx.creator, adoption, value: 7)
    revenue = kpi_fixture(ctx.creator, space_id: ctx.sales.id, name: "Revenue")
    churn = kpi_fixture(ctx.creator, space_id: ctx.sales.id, name: "Churn")
    hidden = kpi_fixture(ctx.creator, space_id: ctx.private.id)
    kpi_entry_fixture(ctx.creator, revenue, value: 0, period: ~D[2026-12-01])
    kpi_entry_fixture(ctx.creator, revenue, value: 10, period: ~D[2026-11-01])

    editor = Factory.log_in_person(ctx, :creator)
    assert {200, _} = mutation(editor.conn, [:work_maps, :save_layout_and_hierarchy], %{pinned_kpi_ids: Enum.map([revenue, hidden], &Paths.kpi_id/1)})
    assert {200, _} = mutation(editor.conn, [:work_maps, :save_layout_and_hierarchy], %{space_id: Paths.space_id(ctx.sales), pinned_kpi_ids: [Paths.kpi_id(churn)]})

    assert %{kpis: [first], total_count: 3, pinned_count: 1, space_count: 2} = list(ctx, %{limit: 1})
    assert first.kpi.id == Paths.kpi_id(churn)
    assert %{recent_values: [], value: nil} = first.kpi
    refute first.pinned

    assert %{kpis: [second], total_count: 3, pinned_count: 1} = list(ctx, %{limit: 1, offset: 1})
    assert %{name: "Revenue", period: "2026-12-01", cadence: "monthly", space_name: "Sales"} = second.kpi
    assert second.kpi.value == 0.0
    assert second.kpi.recent_values == [10.0, 0.0]
    assert second.champion.id == Paths.person_id(ctx.creator)
    assert second.pinned
    assert %{kpis: [%{kpi: %{name: "Adoption", recent_values: [7.0]}}]} = list(ctx, %{offset: 2})
    assert %{kpis: [], total_count: 3, pinned_count: 1} = list(ctx, %{offset: 3})
    assert %{total_count: 1, space_count: 1, pinned_count: 0} = list(ctx, %{space_id: Paths.space_id(ctx.support)})
    assert %{kpis: [], total_count: 0, pinned_count: 0} = list(ctx, %{space_id: Paths.space_id(ctx.private)})
  end

  test "filters and links use distinct, visible open goals across spaces", ctx do
    kpi = kpi_fixture(ctx.creator, space_id: ctx.sales.id, name: "Team % growth")
    hidden_only = kpi_fixture(ctx.creator, space_id: ctx.sales.id, name: "Team sales")
    target = [kpi_id: kpi.id, baseline_period: ~D[2026-11-01]]

    ctx =
      ctx
      |> Factory.add_goal(:growth, :sales, name: "Growth")
      |> Factory.add_goal(:launch, :private, name: "Launch", company_access: Binding.view_access())
      |> Factory.add_goal(:secret, :sales, company_access: 0, space_access: 0)
      |> Factory.add_goal(:closed, :sales)
      |> Factory.add_goal_target(:first, :growth, target)
      |> Factory.add_goal_target(:duplicate, :growth, target)
      |> Factory.add_goal_target(:second, :launch, target)
      |> Factory.add_goal_target(:third, :closed, target)
      |> Factory.add_goal_target(:hidden, :secret, Keyword.put(target, :kpi_id, hidden_only.id))
      |> Factory.close_goal(:closed)

    assert %{kpis: [row], total_count: 1} = list(ctx, %{has_active_goals: true})
    assert Enum.map(row.active_goals, & &1.id) == Enum.map([ctx.growth, ctx.launch], &Paths.goal_id/1)
    assert %{kpis: [%{active_goals: [], kpi: %{name: "Team sales"}}], total_count: 1} = list(ctx, %{has_active_goals: false})
    assert %{kpis: [^row]} = list(ctx, %{query: " TEAM % ", space_id: Paths.space_id(ctx.sales)})
    assert %{kpis: [^row]} = list(ctx, %{active_goal_id: Paths.goal_id(ctx.launch)})
    assert %{kpis: [], total_count: 0} = list(ctx, %{active_goal_id: Paths.goal_id(ctx.secret)})
    assert %{kpis: [], total_count: 0} = list(ctx, %{active_goal_id: Paths.goal_id(ctx.closed)})
  end

  test "rejects pagination outside the supported range", ctx do
    for inputs <- [%{limit: 0}, %{limit: 101}, %{offset: -1}] do
      assert {400, _} = query(ctx.conn, [:kpis, :list_company_kpis], inputs)
    end
  end

  defp list(ctx, inputs) do
    assert {200, result} = query(ctx.conn, [:kpis, :list_company_kpis], inputs)
    result
  end
end
