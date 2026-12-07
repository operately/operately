defmodule Operately.Features.CompanyKpisTest do
  use Operately.FeatureCase

  alias Operately.Support.Features.CompanyKpisSteps, as: Steps
  alias Operately.Support.Features.KpiGoalLinksSteps, as: LinkedKpis

  feature "browse company KPIs from the Work Map and return to filtered results", ctx do
    ctx
    |> LinkedKpis.setup(:creator)
    |> Steps.setup_index_readings()
    |> Steps.open_from_work_map()
    |> Steps.filter_and_follow_kpi()
    |> LinkedKpis.visit_measured_goal()
    |> Steps.return_to_index()
    |> Steps.create_kpi_in_metrics()
  end

  feature "a viewer can browse KPIs without a creation action", ctx do
    ctx =
      ctx
      |> Operately.Support.Features.WorkMapSteps.given_there_is_a_space_with_view_access()
      |> Operately.Support.Features.WorkMapSteps.given_user_has_view_access_to_general_space()
      |> Factory.enable_feature("work_map_v2")

    ctx
    |> UI.visit(Paths.company_kpis_path(ctx.company))
    |> UI.click(testid: "company-kpi-space")
    |> UI.click_button(ctx.view_space.name)
    |> UI.wait_until_text(ctx.view_space.name, testid: "company-kpi-space")
    |> UI.assert_has(testid: "total-kpi-count")
    |> UI.refute_has(testid: "new-company-kpi")
  end

  feature "direct visits to the disabled index return to the company Work Map", ctx do
    ctx = LinkedKpis.setup(ctx, :creator)

    ctx
    |> Factory.disable_feature("work_map_v2")
    |> UI.visit(Paths.company_kpis_path(ctx.company))
    |> UI.assert_page(Paths.work_map_path(ctx.company))
    |> UI.refute_has(testid: "company-kpis")
  end
end
