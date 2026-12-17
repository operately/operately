defmodule Operately.Features.WorkMap.SpaceTabsTest do
  use Operately.FeatureCase

  alias Operately.Support.Features.WorkMapSteps, as: Steps

  setup ctx do
    ctx
    |> Steps.setup_company_work_map()
    |> Steps.setup_space_work_map()
  end

  describe "Space Work Map" do
    feature "The default view displays active goals and projects", ctx do
      ctx
      |> Steps.visit_space_work_map(:space)
      |> Steps.assert_space_ongoing_goals_are_displayed()
      |> Steps.assert_space_ongoing_projects_are_displayed()
      |> Steps.refute_space_paused_projects_are_displayed()
      |> Steps.refute_space_completed_items_are_displayed()
    end

    feature "Only goals are displayed from the old goals link", ctx do
      ctx
      |> Steps.visit_space_work_map_tab(:goals)
      |> Steps.assert_space_ongoing_goals_are_displayed()
      |> Steps.refute_space_ongoing_projects_are_displayed()
    end

    feature "Only projects are displayed from the old projects link", ctx do
      ctx
      |> Steps.visit_space_work_map_tab(:projects)
      |> Steps.assert_space_ongoing_projects_are_displayed()
      |> Steps.refute_space_ongoing_goals_are_displayed()
    end

    feature "Only paused projects are displayed from the old paused link", ctx do
      ctx
      |> Steps.visit_space_work_map_tab(:paused)
      |> Steps.assert_space_paused_projects_are_displayed()
      |> Steps.refute_space_ongoing_projects_are_displayed()
      |> Steps.refute_space_ongoing_goals_are_displayed()
    end

    feature "Only completed projects and goals are displayed from the old completed link", ctx do
      ctx
      |> Steps.visit_space_work_map_tab(:completed)
      |> Steps.assert_space_completed_items_are_displayed()
      |> Steps.refute_space_ongoing_projects_are_displayed()
      |> Steps.refute_space_ongoing_goals_are_displayed()
    end
  end
end
