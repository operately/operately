defmodule Operately.Support.Features.CompanyKpisSteps do
  use Operately.FeatureCase

  import Operately.KpisFixtures

  step :setup_index_readings, ctx do
    kpi = kpi_fixture(ctx.creator, space_id: ctx.metrics.id, name: "Weekly active teams", unit: "teams", cadence: :weekly)
    ctx = Map.put(ctx, :kpi, kpi)

    for {date, value} <- [{~D[2026-10-05], 120}, {~D[2026-10-12], 125}, {~D[2026-11-09], 126}, {~D[2026-11-16], 128}, {~D[2026-12-01], 130}] do
      kpi_entry_fixture(ctx.creator, kpi, period: date, value: value)
    end

    ctx =
      ctx
      |> Factory.add_goal_target(:target, :goal, name: "Weekly active teams", kpi_id: kpi.id, baseline_period: ~D[2026-10-05], from: 120, to: 144, unit: "teams")
      |> Factory.add_goal(:launch, :planning, name: "Launch")
      |> Factory.add_goal_target(:launch_target, :launch, kpi_id: kpi.id, baseline_period: ~D[2026-10-12], from: 125, to: 130, unit: "teams")
      |> Factory.close_goal(:launch)

    kpi_entry_fixture(ctx.creator, kpi, period: ~D[2026-12-07], value: 133)
    ctx
  end

  step :open_from_work_map, ctx do
    path = Paths.company_kpis_path(ctx.company)

    ctx
    |> UI.visit(Paths.work_map_path(ctx.company) <> "/v2?showKpis=true")
    |> UI.click(testid: "manage-work-map-pins")
    |> UI.assert_has(css: "[role='dialog'] a[href='#{path}']")
    |> UI.send_keys([:escape])
    |> UI.click(css: "section a[href='#{path}']")
    |> UI.assert_has(testid: "total-kpi-count")
    |> UI.refute_has(css: "table a[href='#{Paths.goal_path(ctx.company, ctx.launch)}']")
  end

  step :filter_and_follow_kpi, ctx do
    path = Paths.space_kpi_path(ctx.company, ctx.metrics, ctx.kpi)

    ctx
    |> UI.fill(testid: "company-kpi-search", with: ctx.kpi.name)
    |> UI.click(testid: "company-kpi-goal")
    |> UI.click_button(ctx.goal.name)
    |> UI.assert_has(css: "table a[href='#{Paths.goal_path(ctx.company, ctx.goal)}']")
    |> UI.click(css: "table a[href='#{path}']")
    |> UI.assert_has(testid: "kpi-history")
    |> UI.assert_text("133", testid: "kpi-current-value")
    |> UI.assert_has(testid: "measured-goal-#{Paths.goal_id(ctx.launch)}")
  end

  step :return_to_index, ctx do
    ctx = UI.assert_has(ctx, testid: "goal-name-field")
    Wallaby.Browser.execute_script(ctx.session, "history.back()")
    ctx = UI.assert_has(ctx, testid: "kpi-history")
    Wallaby.Browser.execute_script(ctx.session, "history.back()")

    ctx
    |> UI.assert_has(testid: "company-kpi-search", value: ctx.kpi.name)
    |> UI.wait_until_text(ctx.goal.name, testid: "company-kpi-goal")
    |> UI.assert_has(testid: "total-kpi-count")
  end

  step :create_kpi_in_metrics, ctx do
    ctx
    |> UI.click(testid: "new-company-kpi")
    |> UI.click(testid: "create-kpi-in-#{Paths.space_id(ctx.metrics)}")
    |> UI.assert_page(Paths.space_kpis_path(ctx.company, ctx.metrics))
    |> UI.assert_has(testid: "new-kpi-modal")
    |> UI.fill(testid: "name", with: "Monthly registrations")
    |> UI.fill(testid: "unit", with: "people")
    |> UI.click(testid: "submit")
    |> UI.refute_has(testid: "new-kpi-modal")
    |> UI.visit(Paths.company_kpis_path(ctx.company) <> "?q=registrations")
    |> UI.assert_has(css: "table a[href^='#{Paths.space_kpis_path(ctx.company, ctx.metrics)}/']")
    |> UI.visit(Paths.company_kpis_path(ctx.company) <> "?space=old-#{Paths.space_id(ctx.metrics.id)}&goal=old-#{Paths.goal_id(ctx.goal.id)}")
    |> UI.wait_until_text(ctx.metrics.name, testid: "company-kpi-space")
    |> UI.wait_until_text(ctx.goal.name, testid: "company-kpi-goal")
    |> UI.assert_has(css: "table a[href='#{Paths.space_kpi_path(ctx.company, ctx.metrics, ctx.kpi)}']")
  end
end
