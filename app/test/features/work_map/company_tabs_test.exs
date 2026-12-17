defmodule Operately.Features.WorkMap.CompanyTabsTest do
  use Operately.FeatureCase

  alias Operately.Support.Features.WorkMapSteps, as: Steps

  setup ctx, do: Steps.setup_company_work_map(ctx)

  describe "Company Work Map" do
    feature "The default view displays active goals and projects", ctx do
      ctx
      |> Steps.visit_company_work_map()
      |> Steps.assert_company_goals_are_displayed()
      |> Steps.assert_company_projects_are_displayed()
    end

    feature "Only goals are displayed from the old goals link", ctx do
      ctx
      |> Steps.visit_company_work_map_tab(:goals)
      |> Steps.assert_company_goals_are_displayed()
      |> Steps.refute_company_projects_are_displayed()
    end

    feature "The old projects link includes parent goals for context", ctx do
      ctx
      |> Steps.visit_company_work_map_tab(:projects)
      |> Steps.assert_company_projects_are_displayed()
      |> Steps.assert_company_goals_are_displayed()
    end

    feature "The old paused link shows paused projects and their parent goals", ctx do
      ctx
      |> Steps.given_company_projects_are_paused()
      |> Steps.visit_company_work_map_tab(:paused)
      |> Steps.assert_company_paused_projects_are_displayed()
      |> Steps.assert_paused_project_parent_context()
      |> Steps.refute_company_active_projects_are_displayed()
    end

    feature "Only completed goals and projects are displayed from the old completed link", ctx do
      ctx
      |> Steps.given_company_projects_are_completed()
      |> Steps.given_company_goal_is_completed()
      |> Steps.visit_company_work_map_tab(:completed)
      |> Steps.assert_company_completed_items_are_displayed()
      |> Steps.refute_company_active_projects_are_displayed()
      |> Steps.refute_company_active_goals_are_displayed()
    end
  end
end
