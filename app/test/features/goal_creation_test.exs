defmodule Operately.Features.GoalCreationTest do
  use Operately.FeatureCase
  alias Operately.Support.Features.GoalCreationTestSteps, as: Steps

  setup ctx, do: Steps.setup(ctx)

  feature "create a new goal", ctx do
    ctx
    |> Steps.given_an_extra_space_exists()
    |> Steps.visit_new_goal_page()
    |> Steps.fill_in_goal_form("Example Goal")
    |> Steps.submit()
    |> Steps.assert_goal_added("Example Goal")
    |> Steps.assert_goal_docs_and_files_tab_visible()
    |> Steps.open_goal_docs_and_files()
    |> Steps.assert_goal_docs_and_files_empty_state()
  end

  feature "create a goal when General is the only space", ctx do
    ctx
    |> Steps.visit_new_goal_page()
    |> Steps.assert_general_space_selected()
    |> Steps.fill_in_goal_name("Goal in General")
    |> Steps.submit()
    |> Steps.assert_goal_added("Goal in General")
    |> Steps.assert_goal_in_general_space()
  end

  feature "creating subgoals refreshes the parent on each return", ctx do
    ctx
    |> Steps.given_an_extra_space_exists()
    |> Steps.given_a_goal_exists(%{name: "Existing Goal"})
    |> Steps.visit_goal_page()
    |> Steps.click_add_goal_in_related_work()
    |> Steps.assert_subgoal_form_title_and_subtitle()
    |> Steps.fill_in_goal_name("Example Subgoal")
    |> Steps.submit()
    |> Steps.assert_parent_goal()
    |> Steps.return_to_parent_and_assert_subgoal("Example Subgoal")
    |> Steps.click_add_goal_in_related_work()
    |> Steps.fill_in_goal_name("Second Subgoal")
    |> Steps.submit()
    |> Steps.assert_parent_goal()
    |> Steps.return_to_parent_and_assert_subgoal("Second Subgoal")
  end

  feature "create a new goal from the company work map", ctx do
    ctx
    |> Steps.given_an_extra_space_exists()
    |> Steps.visit_company_work_map()
    |> Steps.click_add_goal_button()
    |> Steps.fill_in_work_item_form("Example Goal")
    |> Steps.submit()
    |> Steps.assert_work_item_added("Example Goal")
  end

  feature "create a subgoal from the company work map", ctx do
    ctx
    |> Steps.given_an_extra_space_exists()
    |> Steps.given_a_goal_exists(%{name: "Existing Goal"})
    |> Steps.visit_company_work_map()
    |> Steps.hover_over_and_click_add_button("Existing Goal")
    |> Steps.fill_in_work_item_form("Example Goal")
    |> Steps.submit()
    |> Steps.assert_subgoal_added("Example Goal")
  end
end
