defmodule Operately.Features.ProfileTest do
  use Operately.FeatureCase
  alias Operately.Support.Features.ProfileSteps, as: Steps

  setup ctx do
    ctx = Steps.given_a_person_exists_with_manager_reports_and_peers(ctx)
    Operately.Support.Features.UI.login_as(ctx, ctx.person)
  end

  feature "German selection persists after saving and reloading", ctx do
    ctx
    |> Steps.use_narrow_window()
    |> Steps.visit_preferences_page()
    |> Steps.select_german()
    |> Steps.submit_preferences()
    |> Steps.assert_german_account()
    |> Steps.visit_preferences_page()
    |> Steps.assert_german_preference()
  end

  feature "Russian selection persists after saving and reloading", ctx do
    ctx
    |> Steps.use_narrow_window()
    |> Steps.visit_preferences_page()
    |> Steps.select_russian()
    |> Steps.submit_preferences()
    |> Steps.assert_russian_account()
    |> Steps.visit_preferences_page()
    |> Steps.assert_russian_preference()
  end

  feature "Spanish selection persists after saving and reloading", ctx do
    ctx
    |> Steps.use_narrow_window()
    |> Steps.visit_preferences_page()
    |> Steps.select_spanish()
    |> Steps.submit_preferences()
    |> Steps.assert_spanish_account()
    |> Steps.visit_preferences_page()
    |> Steps.assert_spanish_preference()
  end

  feature "French selection persists after saving and reloading", ctx do
    ctx
    |> Steps.use_narrow_window()
    |> Steps.visit_preferences_page()
    |> Steps.select_french()
    |> Steps.submit_preferences()
    |> Steps.assert_french_account()
    |> Steps.visit_preferences_page()
    |> Steps.assert_french_preference()
  end

  feature "view recent activity", ctx do
    ctx
    |> Steps.given_projects_exist_for_person()
    |> Steps.visit_profile_page()
    |> Steps.assert_recent_activity_visible()
  end

  feature "open contact details from the company policy button when GitHub is missing", ctx do
    ctx
    |> Steps.require_github_contact_method()
    |> Steps.visit_profile_page()
    |> Steps.click_update_contact_details_button()
    |> Steps.assert_github_contact_policy_warning()
  end

  feature "add a GitHub username from the profile editor and view it on the profile", ctx do
    ctx
    |> Steps.visit_profile_edit_page()
    |> Steps.add_contact_method(type: "github", value: "@Alex-Dev")
    |> Steps.visit_profile_page()
    |> Steps.click_about_tab()
    |> Steps.assert_contact_method_linked(href: "https://github.com/Alex-Dev", value: "Alex-Dev")
  end

  feature "add LinkedIn and X profile links from the profile editor and view them on the profile", ctx do
    linkedin = "https://www.linkedin.com/in/alex?trk=public_profile"
    x = "https://twitter.com/alex"

    ctx
    |> Steps.visit_profile_edit_page()
    |> Steps.add_contact_method(type: "linkedin", value: linkedin)
    |> Steps.add_contact_method(type: "x", value: x)
    |> Steps.visit_profile_page()
    |> Steps.click_about_tab()
    |> Steps.assert_contact_method_linked(href: linkedin, value: linkedin)
    |> Steps.assert_contact_method_linked(href: x, value: x)
  end

  feature "view about me on your profile", ctx do
    about_me = "I love modal jazz and clean APIs."

    ctx
    |> Steps.given_person_about_me(content: about_me)
    |> Steps.visit_profile_page()
    |> Steps.click_about_tab()
    |> Steps.assert_about_me_visible(text: about_me)
  end

  feature "view about me on another profile", ctx do
    about_me = "Always happy to pair on tough bugs."

    ctx
    |> Steps.given_person_about_me(person_key: :manager, content: about_me)
    |> Steps.visit_profile_page(person_key: :manager)
    |> Steps.click_about_tab()
    |> Steps.assert_about_me_visible(text: about_me)
  end

  feature "view colleagues", ctx do
    ctx
    |> Steps.visit_profile_page()
    |> Steps.click_about_tab()
    |> Steps.assert_manager_visible()
    |> Steps.assert_reports_visible()
    |> Steps.assert_peers_visible()
  end

  feature "view manager's profile", ctx do
    ctx
    |> Steps.visit_profile_page()
    |> Steps.click_about_tab()
    |> Steps.click_manager()
    |> Steps.assert_on_manager_profile()
    |> Steps.assert_person_listed_as_report_on_manager_profile()
  end

  feature "edit about me from profile edit page", ctx do
    about_me = "Here to unblock teams and ship great work."

    ctx
    |> Steps.visit_profile_edit_page()
    |> Steps.fill_about_me(text: about_me)
    |> Steps.submit_profile_changes()
    |> Steps.visit_profile_page()
    |> Steps.click_about_tab()
    |> Steps.assert_about_me_visible(text: about_me)
  end

  feature "view assigned goals and projects", ctx do
    ctx
    |> Steps.given_goals_exist_for_person()
    |> Steps.given_projects_exist_for_person()
    |> Steps.visit_profile_page()
    |> Steps.click_assigned_tab()
    |> Steps.assert_assinged_goals_and_projects_visible()
    |> Steps.refute_reviewing_goals_and_projects_visible()
  end

  feature "view reviewing goals and projects", ctx do
    ctx
    |> Steps.given_goals_exist_for_person()
    |> Steps.given_projects_exist_for_person()
    |> Steps.visit_profile_page()
    |> Steps.click_reviewing_tab()
    |> Steps.assert_reviewing_goals_and_projects_visible()
    |> Steps.refute_assinged_goals_and_projects_visible()
  end

  feature "view completed goals and projects", ctx do
    ctx
    |> Steps.given_goals_exist_for_person()
    |> Steps.given_projects_exist_for_person()
    |> Steps.given_a_goal_is_closed()
    |> Steps.given_a_project_is_closed()
    |> Steps.visit_profile_page()
    |> Steps.click_completed_tab()
    |> Steps.assert_only_completed_goals_and_projects_visible()
  end

  feature "view paused projects", ctx do
    ctx
    |> Steps.given_goals_exist_for_person()
    |> Steps.given_projects_exist_for_person()
    |> Steps.given_a_project_is_paused()
    |> Steps.visit_profile_page()
    |> Steps.click_paused_tab()
    |> Steps.assert_only_paused_project_visible()
  end

  feature "paused items appear when user is the reviewer", ctx do
    ctx = Steps.given_project_with_user_as_reviewer_exists(ctx)

    ctx
    |> Steps.visit_profile_page()
    |> Steps.click_assigned_tab()
    |> Steps.refute_item_visible(name: ctx.project.name)
    |> Steps.click_reviewing_tab()
    |> Steps.assert_item_visible(name: ctx.project.name)

    ctx
    |> Steps.given_a_project_is_paused(project_key: :project)
    |> Steps.visit_profile_page()
    |> Steps.click_reviewing_tab()
    |> Steps.refute_item_visible(name: ctx.project.name)
    |> Steps.click_paused_tab()
    |> Steps.assert_item_visible(name: ctx.project.name)
  end

  feature "completed items appear when user is the reviewer", ctx do
    ctx = Steps.given_project_with_user_as_reviewer_exists(ctx)
    ctx = Steps.given_goal_with_user_as_reviewer_exists(ctx)

    ctx
    |> Steps.visit_profile_page()
    |> Steps.click_assigned_tab()
    |> Steps.refute_item_visible(name: ctx.project.name)
    |> Steps.refute_item_visible(name: ctx.goal.name)
    |> Steps.click_reviewing_tab()
    |> Steps.assert_item_visible(name: ctx.project.name)
    |> Steps.assert_item_visible(name: ctx.goal.name)

    ctx
    |> Steps.given_a_project_is_closed(project_key: :project)
    |> Steps.given_a_goal_is_closed(goal_key: :goal)
    |> Steps.visit_profile_page()
    |> Steps.click_reviewing_tab()
    |> Steps.refute_item_visible(name: ctx.project.name)
    |> Steps.refute_item_visible(name: ctx.goal.name)
    |> Steps.click_completed_tab()
    |> Steps.assert_item_visible(name: ctx.project.name)
    |> Steps.assert_item_visible(name: ctx.goal.name)
  end

  feature "view tasks assigned to yourself", ctx do
    task_name = "Prepare launch checklist"

    ctx
    |> Steps.given_task_assigned_to_person(task_name: task_name)
    |> Steps.visit_profile_page()
    |> Steps.click_tasks_tab()
    |> Steps.assert_item_visible(name: task_name)
  end

  feature "shows assigned dates only in the tasks tab", ctx do
    ctx
    |> Steps.given_task_assigned_to_person(task_name: "Prepare launch checklist")
    |> Steps.visit_profile_page()
    |> Steps.click_tasks_tab()
    |> Steps.assert_assigned_on_column_visible()
    |> Steps.click_assigned_tab()
    |> Steps.refute_assigned_on_column_visible()
    |> Steps.click_reviewing_tab()
    |> Steps.refute_assigned_on_column_visible()
    |> Steps.click_paused_tab()
    |> Steps.refute_assigned_on_column_visible()
    |> Steps.click_completed_tab()
    |> Steps.refute_assigned_on_column_visible()
  end

  feature "view tasks assigned to another person", ctx do
    task_name = "Prepare launch checklist"

    ctx
    |> Steps.given_task_assigned_to_person(task_name: task_name)
    |> Steps.login_as_another_person()
    |> Steps.visit_profile_page()
    |> Steps.click_tasks_tab()
    |> Steps.assert_item_visible(name: task_name)
  end

  feature "tasks from closed projects are hidden", ctx do
    active_task_name = "Active project task"
    closed_task_name = "Closed project task"

    ctx
    |> Steps.given_task_assigned_to_person(task_key: :active_task, project_key: :active_project, task_name: active_task_name, project_name: "Active Project")
    |> Steps.given_task_assigned_to_person(task_key: :closed_task, project_key: :closed_project, task_name: closed_task_name, project_name: "Closed Project")
    |> Steps.given_task_project_is_closed(project_key: :closed_project)
    |> Steps.visit_profile_page()
    |> Steps.click_tasks_tab()
    |> Steps.assert_item_visible(name: active_task_name)
    |> Steps.refute_item_visible(name: closed_task_name)
  end

  feature "tasks from paused projects are hidden", ctx do
    active_task_name = "In-flight task"
    paused_task_name = "Paused project task"

    ctx
    |> Steps.given_task_assigned_to_person(task_key: :active_task, project_key: :active_project, task_name: active_task_name, project_name: "Active Project")
    |> Steps.given_task_assigned_to_person(task_key: :paused_task, project_key: :paused_project, task_name: paused_task_name, project_name: "Paused Project")
    |> Steps.given_task_project_is_paused(project_key: :paused_project)
    |> Steps.visit_profile_page()
    |> Steps.click_tasks_tab()
    |> Steps.assert_item_visible(name: active_task_name)
    |> Steps.refute_item_visible(name: paused_task_name)
  end

  feature "tasks with closed statuses are hidden", ctx do
    open_task_name = "Task still open"
    closed_status_task_name = "Completed task"

    ctx
    |> Steps.given_task_assigned_to_person(task_key: :open_task, project_key: :open_project, task_name: open_task_name, project_name: "Open Project")
    |> Steps.given_task_assigned_to_person(task_key: :closed_status_task, project_key: :closed_status_project, task_name: closed_status_task_name, project_name: "Closed Status Project")
    |> Steps.given_task_has_closed_status(task_key: :closed_status_task, project_key: :closed_status_project)
    |> Steps.visit_profile_page()
    |> Steps.click_tasks_tab()
    |> Steps.assert_item_visible(name: open_task_name)
    |> Steps.refute_item_visible(name: closed_status_task_name)
  end

  feature "clicking on a project task opens a slide-in over My Work", ctx do
    task_name = "Project Task"

    ctx
    |> Steps.given_task_assigned_to_person(task_name: task_name)
    |> Steps.visit_profile_page()
    |> Steps.click_tasks_tab()
    |> Steps.click_task(task_name: task_name)
    |> Steps.assert_task_slide_in_open(task_name: task_name, parent: :task_project)
    |> Steps.close_task_and_assert_back_on_profile(task_name: task_name)
  end

  feature "clicking on a space task opens a slide-in over My Work", ctx do
    task_name = "Space Task"

    ctx
    |> Steps.given_space_task_assigned_to_person(task_name: task_name)
    |> Steps.visit_profile_page()
    |> Steps.click_tasks_tab()
    |> Steps.click_task(task_name: task_name)
    |> Steps.assert_task_slide_in_open(task_name: task_name, parent: :space)
    |> Steps.close_task_and_assert_back_on_profile(task_name: task_name)
  end

  feature "a profile link opens the completed project task on its own page", ctx do
    task_name = "Completed project task"

    ctx
    |> Steps.given_task_assigned_to_person(task_name: task_name)
    |> Steps.given_task_has_closed_status(task_key: :task, project_key: :task_project)
    |> Steps.visit_profile_task_link(:task)
    |> Steps.assert_project_task_page_open(task_name: task_name)
  end

  feature "a profile link opens the completed space task on its board", ctx do
    task_name = "Completed space task"

    ctx
    |> Steps.given_space_task_assigned_to_person(task_name: task_name)
    |> Steps.given_space_task_is_completed()
    |> Steps.visit_profile_task_link(:space_task)
    |> Steps.assert_space_task_board_open(task_name: task_name)
  end

  feature "assignments email toggle controls cron emails", ctx do
    ctx
    |> Steps.visit_notification_settings_page()
    |> Steps.assert_assignments_email_enabled()
    |> Steps.assert_person_in_assignments_cron()
    |> Steps.disable_assignments_email()
    |> Steps.assert_person_not_in_assignments_cron()
    |> Steps.visit_notification_settings_page()
    |> Steps.enable_assignments_email()
    |> Steps.assert_person_in_assignments_cron()
  end

  describe "Permissions" do
    feature "Task space is hidden when user has no access", ctx do
      ctx
      |> Steps.given_task_and_project_assigned_to_person()
      |> Steps.assert_person_cant_see_space()
      |> Steps.visit_profile_page()
      |> Steps.click_tasks_tab()
      |> Steps.assert_project_task_context()
    end

    feature "Project tasks show their project even when the user can also see its space", ctx do
      ctx
      |> Steps.given_task_and_project_assigned_to_person()
      |> Steps.given_person_is_member_of_space()
      |> Steps.assert_person_can_see_space()
      |> Steps.visit_profile_page()
      |> Steps.click_tasks_tab()
      |> Steps.assert_project_task_context()
    end

    feature "Project space is hidden when user has no access", ctx do
      ctx
      |> Steps.given_task_and_project_assigned_to_person()
      |> Steps.assert_person_cant_see_space()
      |> Steps.visit_profile_page()
      |> Steps.click_assigned_tab()
      |> Steps.assert_project_space_hidden()
    end

    feature "Project space is visible when user has access", ctx do
      ctx
      |> Steps.given_task_and_project_assigned_to_person()
      |> Steps.given_person_is_member_of_space()
      |> Steps.assert_person_can_see_space()
      |> Steps.visit_profile_page()
      |> Steps.click_assigned_tab()
      |> Steps.assert_project_space_visible()
    end
  end
end
