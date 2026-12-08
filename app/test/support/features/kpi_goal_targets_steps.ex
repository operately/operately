defmodule Operately.Support.Features.KpiGoalTargetsSteps do
  use Operately.FeatureCase
  import Operately.KpisFixtures

  def setup(ctx) do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:metrics)
      |> Factory.add_space(:planning)
      |> Factory.add_goal(:goal, :planning)
      |> Factory.enable_feature("work_map_v2")
      |> Factory.log_in_person(:creator)

    Map.put(ctx, :kpi, kpi_fixture(ctx.creator, space_id: ctx.metrics.id))
  end

  step :visit_goal, ctx do
    UI.visit(ctx, Paths.goal_path(ctx.company, ctx.goal))
  end

  step :record_reading, ctx do
    kpi_entry_fixture(ctx.creator, ctx.kpi, value: 120)
    ctx
  end

  step :add_measured_target, ctx do
    ctx
    |> UI.click(testid: "link-kpi-target")
    |> UI.assert_has(css: "[role='dialog'] input:focus")
    |> UI.send_keys([:escape])
    |> UI.assert_has(css: "button[data-test-id='link-kpi-target']:focus")
    |> UI.send_keys([:enter])
    |> UI.click(testid: "choose-target-#{Paths.kpi_id(ctx.kpi)}")
    |> UI.fill(testid: "kpi-amount", with: "20")
    |> UI.click(testid: "save-kpi-target")
    |> UI.assert_has(testid: UI.testid(["target", ctx.kpi.name]))

    assert %{from: 120.0, to: 144.0} = Operately.Repo.get_by!(Operately.Goals.Target, goal_id: ctx.goal.id, kpi_id: ctx.kpi.id)
    ctx
  end

  step :edit_measured_target, ctx do
    ctx
    |> UI.click(testid: UI.testid(["target", ctx.kpi.name]))
    |> UI.click(testid: UI.testid(["edit-target", ctx.kpi.name]))
    |> UI.fill(testid: "kpi-amount", with: "160")
    |> UI.click(testid: "save-kpi-target")
    |> UI.refute_has(testid: "kpi-target-form")

    assert %{from: 120.0, to: 160.0} = Operately.Repo.get_by!(Operately.Goals.Target, goal_id: ctx.goal.id, kpi_id: ctx.kpi.id)
    ctx
  end

  step :verify_flag_off, ctx do
    ctx
    |> Factory.disable_feature("work_map_v2")
    |> visit_goal()
    |> UI.assert_has(testid: "add-target")
    |> UI.refute_has(testid: "link-kpi-target")
    |> UI.refute_has(testid: UI.testid(["target", ctx.kpi.name]))
    |> UI.visit(Paths.space_kpi_path(ctx.company, ctx.metrics, ctx.kpi))
    |> UI.assert_has(testid: "kpi-history")
    |> UI.refute_has(testid: "measured-goal-#{Paths.goal_id(ctx.goal)}")
  end

  step :setup_measured_target, ctx do
    baseline = kpi_entry_fixture(ctx.creator, ctx.kpi, value: 120, period: ~D[2026-10-05])
    entry = kpi_entry_fixture(ctx.creator, ctx.kpi, value: 126, period: ~D[2026-11-09])

    ctx
    |> Factory.add_goal_target(:target, :goal, name: "Grow adoption", kpi_id: ctx.kpi.id, baseline_period: baseline.period, from: 120, to: 144, unit: ctx.kpi.unit)
    |> Map.put(:entry, entry)
  end

  step :verify_check_in_source, ctx do
    form = Paths.goal_check_in_new_path(ctx.company, ctx.goal)
    source = "a[href$='/spaces/#{Paths.space_id(ctx.metrics.id)}/kpis/#{Paths.kpi_id(ctx.kpi.id)}']"

    ctx
    |> UI.visit(form)
    |> UI.assert_has(css: source <> "[target='_blank']")
    |> Factory.disable_feature("work_map_v2")
    |> UI.visit(form)
    |> UI.assert_has(Wallaby.Query.css("input[data-test-id^='target-input-']", minimum: 1))
    |> UI.refute_has(css: source)
  end

  step :visit_target_source, ctx do
    row = UI.testid(["target", ctx.target.name])

    ctx
    |> UI.click(testid: row)
    |> UI.click(css: "[data-test-id='#{row}'] a")
    |> UI.assert_has(testid: "entry-row-#{Paths.kpi_entry_id(ctx.entry)}")
  end

  step :visit_measured_goal, ctx do
    UI.click(ctx, testid: "measured-goal-#{Paths.goal_id(ctx.goal)}")
  end

  step :delete_measured_target, ctx do
    row = UI.testid(["target", ctx.target.name])

    ctx
    |> UI.wait_until_text("128%", testid: row)
    |> UI.click(testid: row)
    |> UI.click(testid: "delete-target")
    |> UI.click(testid: "confirm")
    |> UI.refute_has(testid: row)

    attempts(ctx, 3, fn -> refute Operately.Repo.reload(ctx.target) end)
    assert Operately.Repo.reload!(ctx.entry).value == 128
    ctx
  end
end
