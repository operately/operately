defmodule Operately.Support.Features.WorkMapSteps do
  use Operately.FeatureCase
  alias Operately.Access.Binding
  alias Operately.People.Person

  step :setup_company_work_map, ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space1, name: "Space 1")
    |> Factory.add_space(:space2, name: "Space 2")
    |> Factory.add_goal(:company_goal1, :space1, name: "Company Goal 1")
    |> Factory.add_goal(:company_goal2, :space1, name: "Company Goal 2")
    |> Factory.add_project(:company_root_project1, :space1, name: "Company Root Project 1")
    |> Factory.add_project(:company_root_project2, :space2, name: "Company Root Project 2")
    |> Factory.add_project(:company_child_project1, :space1, goal: :company_goal1, name: "Company Child Project 1")
    |> Factory.add_project(:company_child_project2, :space1, goal: :company_goal2, name: "Company Child Project 2")
    |> Factory.log_in_person(:creator)
  end

  step :setup_space_work_map, ctx do
    ctx
    |> Factory.add_space(:space)
    |> Factory.add_goal(:space_ongoing_goal, :space, name: "Space Ongoing Goal")
    |> Factory.add_goal(:space_closed_goal, :space, name: "Space Closed Goal")
    |> Factory.close_goal(:space_closed_goal)
    |> Factory.add_project(:space_closed_project, :space, name: "Space Closed Project")
    |> Factory.close_project(:space_closed_project)
    |> Factory.add_project(:space_paused_project, :space, name: "Space Paused Project")
    |> Factory.pause_project(:space_paused_project)
    |> Factory.add_project(:space_ongoing_project, :space, name: "Space Ongoing Project")
    |> Factory.log_in_person(:creator)
  end

  step :setup_empty_space_work_map, ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space, name: "Space", company_permissions: Binding.view_access())
    |> Factory.log_in_person(:creator)
  end

  step :setup_empty_private_space_work_map, ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space, name: "Private Space", company_permissions: Binding.no_access())
    |> Factory.log_in_person(:creator)
  end

  step :setup_spaces, ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:edit_space, name: "Editable Space", company_permissions: Binding.edit_access())
    |> Factory.add_space(:view_space, name: "Visible Space", company_permissions: Binding.view_access())
    |> Factory.add_space(:hidden_space, name: "Hidden Space", company_permissions: Binding.no_access())
    |> Factory.add_company_member(:member)
    |> Factory.log_in_person(:member)
  end

  step :given_there_are_items_in_spaces, ctx do
    ctx
    |> Factory.add_goal(:goal, :view_space, name: "Visible Space Goal")
    |> Factory.add_project(:project, :edit_space, name: "Editable Space Project")
  end

  step :given_company_projects_are_paused, ctx do
    ctx
    |> Factory.pause_project(:company_root_project1)
    |> Factory.pause_project(:company_child_project1)
  end

  step :given_company_projects_are_completed, ctx do
    ctx
    |> Factory.close_project(:company_root_project1)
    |> Factory.close_project(:company_child_project1)
  end

  step :given_company_goal_is_completed, ctx do
    Factory.close_goal(ctx, :company_goal1)
  end

  step :given_project_exists, ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space, name: "Marketing")
    |> Factory.add_project(:project, :space, champion: :creator, name: "Project")
    |> Factory.log_in_person(:creator)
  end

  step :given_project_with_milestones_exist, ctx do
    today = Date.utc_today()
    first_deadline = NaiveDateTime.new!(today, ~T[10:00:00]) |> NaiveDateTime.add(2 * 24 * 60 * 60)
    second_deadline = NaiveDateTime.new!(today, ~T[10:00:00]) |> NaiveDateTime.add(4 * 24 * 60 * 60)

    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_project(:project, :space, name: "Project")
    |> Factory.add_project_milestone(:milestone1, :project, title: "First Milestone")
    |> Factory.set_project_milestone_deadline(:milestone1, first_deadline)
    |> Factory.add_project_milestone(:milestone2, :project, title: "Second Milestone")
    |> Factory.set_project_milestone_deadline(:milestone2, second_deadline)
    |> Factory.log_in_person(:creator)
  end

  step :given_goal_with_targets_exist, ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_goal(:goal, :space, name: "Goal")
      |> Factory.log_in_person(:creator)

    [target1, target2] = Operately.Goals.list_targets(ctx.goal.id) |> Enum.sort_by(& &1.index)

    ctx
    |> Map.put(:target1, target1)
    |> Map.put(:target2, target2)
  end

  step :given_project_with_future_start_date_exists, ctx do
    future_start_date = Date.add(Date.utc_today(), 7)
    overdue_check_in = Date.utc_today() |> Date.add(-10) |> Operately.Time.as_datetime()

    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_project(:future_project, :space,
      name: "Future Project",
      timeframe: %{
        contextual_start_date: Operately.ContextualDates.ContextualDate.create_day_date(future_start_date),
        contextual_end_date: Operately.ContextualDates.ContextualDate.create_day_date(Date.add(Date.utc_today(), 30))
      }
    )
    |> Factory.set_project_next_check_in_date(:future_project, overdue_check_in)
    |> Factory.log_in_person(:creator)
  end

  step :visit_company_work_map, ctx do
    UI.visit(ctx, Paths.work_map_path(ctx.company))
  end

  step :add_space_kpis, ctx do
    kpi = Operately.KpisFixtures.kpi_fixture(ctx.creator, %{space_id: ctx.space.id})
    other = Operately.KpisFixtures.kpi_fixture(ctx.creator, %{space_id: ctx.space.id, name: "Active teams"})
    Map.merge(ctx, %{kpi: kpi, unpinned_kpi: other})
  end

  step :add_company_kpi, ctx do
    Map.put(ctx, :kpi, Operately.KpisFixtures.kpi_fixture(ctx.creator, %{space_id: ctx.space1.id}))
  end

  step :add_kpi_from_add_work, ctx, space_name do
    ctx
    |> UI.assert_has(testid: "work-map-kpi-#{Paths.kpi_id(ctx.kpi)}")
    |> UI.click(testid: "work-map-add-work")
    |> UI.click(testid: "work-map-add-kpi")
    |> UI.fill_text_field(testid: "kpi-name", with: "Weekly active teams")
    |> UI.click(testid: "kpi-space")
    |> UI.click(testid: UI.testid(["kpi-space", "search-result", space_name]))
    |> UI.fill_text_field(testid: "kpi-unit", with: "teams")
    |> UI.click(testid: "kpi-cadence")
    |> UI.click(testid: "kpi-cadence-option-weekly")
    |> UI.click(testid: "submit")
  end

  step :assert_kpi_created_and_opened, ctx, space_key do
    space = Map.fetch!(ctx, space_key)

    {:ok, kpi} =
      Wallaby.Browser.retry(fn ->
        case Operately.Repo.get_by(Operately.Kpis.Kpi, name: "Weekly active teams") do
          nil -> {:error, :not_created}
          kpi -> {:ok, kpi}
        end
      end)

    assert kpi.space_id == space.id
    assert kpi.unit == "teams"
    assert kpi.cadence == :weekly

    UI.assert_page(ctx, Paths.space_kpi_path(ctx.company, space, kpi))
  end

  step :pin_kpi, ctx do
    ctx
    |> UI.assert_has(testid: "work-map-kpi-#{Paths.kpi_id(ctx.kpi)}")
    |> UI.click(testid: "manage-work-map-pins")
    |> UI.click(testid: "pin-#{Paths.kpi_id(ctx.kpi)}")
    |> UI.assert_has(testid: "unpin-#{Paths.kpi_id(ctx.kpi)}")
    |> assert_saved_kpi_pins([space_id: ctx.space.id], [ctx.kpi.id])
  end

  # The optimistic button changes before a full page reload is safe.
  def assert_saved_kpi_pins(ctx, owner, expected) do
    assert {:ok, ^expected} =
             Wallaby.Browser.retry(fn ->
               settings = Operately.Repo.get_by(Operately.WorkMaps.Settings, owner)
               saved = if settings, do: settings.pinned_kpi_ids, else: []
               if saved == expected, do: {:ok, saved}, else: {:error, saved}
             end)

    ctx
  end

  step :assert_kpi_pinned, ctx do
    pinned = "[data-test-id='work-map-kpi-#{Paths.kpi_id(ctx.kpi)}']"
    unpinned = "[data-test-id='work-map-kpi-#{Paths.kpi_id(ctx.unpinned_kpi)}']"

    ctx
    |> UI.assert_has(css: pinned <> " + " <> unpinned)
    |> UI.click(testid: "manage-work-map-pins")
    |> UI.assert_has(testid: "unpin-#{Paths.kpi_id(ctx.kpi)}")
  end

  step :assign_project_reviewer, ctx do
    field = "reviewer-#{Paths.project_id(ctx.project)}"
    ctx = ctx
      |> UI.click(testid: field)
      |> UI.click(testid: UI.testid([field, "search-result", ctx.candidate.full_name]))
      |> UI.wait_until_text(Person.short_name(ctx.candidate), testid: field)

    assert Operately.Projects.get_reviewer(ctx.project).id == ctx.candidate.id
    ctx
  end

  step :assign_goal_champion, ctx do
    field = "champion-#{Paths.goal_id(ctx.goal)}"
    ctx =
      ctx
      |> UI.click(testid: field)
      |> UI.click(testid: UI.testid([field, "search-result", ctx.candidate.full_name]))
      |> UI.wait_until_text(Person.short_name(ctx.candidate), testid: field)

    assert Operately.Goals.get_goal!(ctx.goal.id).champion_id == ctx.candidate.id
    ctx
  end

  step :change_goal_due_date, ctx do
    field = "due-date-#{Paths.goal_id(ctx.goal)}"
    date = Date.add(Date.utc_today(), 7)
    ctx = UI.select_day_in_date_field(ctx, testid: field, date: date)

    assert {:ok, ^date} =
             Wallaby.Browser.retry(fn ->
               goal = Operately.Goals.get_goal!(ctx.goal.id)
               saved_date = Operately.ContextualDates.Timeframe.end_date(goal.timeframe)
               if saved_date == date, do: {:ok, saved_date}, else: {:error, saved_date}
             end)

    ctx
  end

  step :assert_read_only_map, ctx do
    ctx
    |> UI.assert_has(css: "a[href='#{Paths.goal_path(ctx.company, ctx.goal)}']")
    |> UI.refute_has(testid: "work-map-organize")
    |> UI.refute_has(testid: "work-map-add-work")
    |> UI.refute_has(testid: "reviewer-#{Paths.goal_id(ctx.goal)}")
    |> UI.refute_has(testid: "champion-#{Paths.goal_id(ctx.goal)}")
    |> UI.refute_has(testid: "due-date-#{Paths.goal_id(ctx.goal)}")
  end

  step :choose_project_template, ctx do
    ctx
    |> UI.click(testid: "work-map-add-work")
    |> UI.click(testid: "work-map-template-picker")
    |> UI.click(testid: "choose-template-#{Paths.project_template_id(ctx.template)}")
    |> UI.click(testid: "use-template")
  end

  step :setup_first_company_map, ctx do
    ctx = ctx |> Factory.setup() |> Factory.log_in_person(:creator)
    {:ok, company} = Operately.Companies.update_company(ctx.company, %{setup_completed: false})
    ctx |> Map.put(:company, company) |> Map.put(:person, ctx.creator)
  end

  step :stage_project_at_top_level, ctx do
    ctx = UI.click(ctx, testid: "work-map-organize")

    UI.execute("drag project beside a top-level project", ctx, fn session ->
      session
      |> Wallaby.Browser.hover(UI.query(testid: "drag-#{Paths.project_id(ctx.company_child_project1)}"))
      |> Wallaby.Browser.button_down()
      |> Wallaby.Browser.move_mouse_by(8, 0)
      |> Wallaby.Browser.hover(UI.query(testid: "drag-#{Paths.project_id(ctx.company_root_project1)}"))
      # Move off the handle and across the row to trigger dragover before releasing.
      |> Wallaby.Browser.move_mouse_by(12, 0)
      |> Wallaby.Browser.move_mouse_by(12, 0)
      |> Wallaby.Browser.button_up()
    end)
    |> UI.assert_has(css: "[data-test-id='save-map-order']:enabled")
  end

  step :cancel_map_changes, ctx do
    ctx = ctx |> UI.click(testid: "cancel-organize") |> UI.assert_has(testid: "work-map-organize")
    assert Operately.Repo.reload!(ctx.company_child_project1).goal_id == ctx.company_goal1.id
    ctx
  end

  step :save_project_at_top_level, ctx do
    ctx = ctx |> UI.click(testid: "save-map-order") |> UI.assert_has(testid: "work-map-organize")
    assert is_nil(Operately.Repo.reload!(ctx.company_child_project1).goal_id)
    ctx
  end

  step :save_timeline_as_default, ctx do
    ctx
    |> UI.click(testid: "work-map-timeline")
    |> UI.assert_has(testid: "work-map-reset-view")
    |> UI.click(testid: "work-map-display")
    |> UI.click(testid: "work-map-save-default")
    |> UI.refute_has(testid: "work-map-reset-view")
  end

  step :assert_timeline_selected, ctx do
    UI.assert_has(ctx, Wallaby.Query.css("[data-test-id='work-map-timeline'][aria-pressed='true']"))
  end

  step :visit_space_work_map, ctx, space_name do
    UI.visit(ctx, Paths.space_work_map_path(ctx.company, ctx[space_name]))
  end

  step :open_zero_state_add_goal, ctx do
    UI.click(ctx, testid: "add-goal")
  end

  step :open_zero_state_add_project, ctx do
    UI.click(ctx, testid: "add-project")
  end

  step :open_quick_add_privacy_settings, ctx do
    UI.click(ctx, testid: "privacy-field")
  end

  step :go_to_goals_tab, ctx do
    UI.click(ctx, testid: "tab-goals")
  end

  step :go_to_projects_tab, ctx do
    UI.click(ctx, testid: "tab-projects")
  end

  step :go_to_paused_tab, ctx do
    UI.click(ctx, testid: "tab-paused")
  end

  step :go_to_completed_tab, ctx do
    UI.click(ctx, testid: "tab-completed")
  end

  step :go_to_all_tab, ctx do
    UI.click_text(ctx, "All work")
  end

  step :collapse_work_map_goal, ctx, goal_key do
    goal = ctx[goal_key]
    testid = UI.testid(["chevron-icon", goal.name])

    UI.click(ctx, testid: testid)
  end

  step :open_work_map_goal, ctx, goal_key do
    goal = ctx[goal_key]
    UI.click_link(ctx, goal.name)
  end

  step :assert_on_goal_page, ctx, goal_key do
    goal = ctx[goal_key]
    UI.assert_page(ctx, Paths.goal_path(ctx.company, goal))
  end

  step :assert_work_map_item_visible, ctx, item_key do
    item = ctx[item_key]
    UI.assert_text(ctx, item.name)
  end

  step :assert_work_map_item_hidden, ctx, item_key do
    item = ctx[item_key]
    UI.refute_text(ctx, item.name)
  end

  step :go_to_space_work_map, ctx do
    UI.click_link(ctx, ctx.space.name)
  end

  step :mark_project_as_completed, ctx do
    ctx
    |> UI.visit(Paths.project_milestone_path(ctx.company, ctx.milestone1))
    |> UI.click_button("Mark complete")
    |> UI.find(UI.query(testid: "milestone-header"), fn el ->
      el
      |> UI.assert_text("Completed")
    end)
    |> UI.sleep(300)
  end

  step :mark_target_as_completed, ctx do
    {:ok, target} = Operately.Goals.update_target(ctx.target1, %{value: 15})

    Map.put(ctx, :target, target)
  end

  #
  # Company Work Map Assertions
  #

  step :assert_company_goals_are_displayed, ctx do
    ctx
    |> UI.assert_text(ctx.company_goal1.name)
    |> UI.assert_text(ctx.company_goal2.name)
  end

  step :assert_company_projects_are_displayed, ctx do
    ctx
    |> UI.assert_text(ctx.company_root_project1.name)
    |> UI.assert_text(ctx.company_root_project2.name)
    |> UI.assert_text(ctx.company_child_project1.name)
    |> UI.assert_text(ctx.company_child_project2.name)
  end

  step :assert_company_paused_projects_are_displayed, ctx do
    ctx
    |> UI.assert_text(ctx.company_root_project1.name)
    |> UI.assert_text(ctx.company_child_project1.name)
  end

  step :assert_company_completed_items_are_displayed, ctx do
    ctx
    |> UI.assert_text(ctx.company_goal1.name)
    |> UI.assert_text(ctx.company_root_project1.name)
    |> UI.assert_text(ctx.company_child_project1.name)
  end

  step :refute_company_goals_are_displayed, ctx do
    ctx
    |> UI.refute_text(ctx.company_goal1.name)
    |> UI.refute_text(ctx.company_goal2.name)
  end

  step :refute_company_projects_are_displayed, ctx do
    ctx
    |> UI.refute_text(ctx.company_root_project1.name)
    |> UI.refute_text(ctx.company_root_project2.name)
    |> UI.refute_text(ctx.company_child_project1.name)
    |> UI.refute_text(ctx.company_child_project2.name)
  end

  step :refute_company_active_projects_are_displayed, ctx do
    ctx
    |> UI.refute_text(ctx.company_root_project2.name)
    |> UI.refute_text(ctx.company_child_project2.name)
  end

  step :refute_company_active_goals_are_displayed, ctx do
    UI.refute_text(ctx, ctx.company_goal2.name)
  end

  #
  # Space Work Map Assertions
  #

  step :assert_space_ongoing_goals_are_displayed, ctx do
    UI.assert_text(ctx, ctx.space_ongoing_goal.name)
  end

  step :assert_space_ongoing_projects_are_displayed, ctx do
    UI.assert_text(ctx, ctx.space_ongoing_project.name)
  end

  step :assert_space_paused_projects_are_displayed, ctx do
    UI.assert_text(ctx, ctx.space_paused_project.name)
  end

  step :assert_space_completed_items_are_displayed, ctx do
    ctx
    |> UI.assert_text(ctx.space_closed_project.name)
    |> UI.assert_text(ctx.space_closed_goal.name)
  end

  step :refute_space_ongoing_goals_are_displayed, ctx do
    UI.refute_text(ctx, ctx.space_ongoing_goal.name)
  end

  step :refute_space_ongoing_projects_are_displayed, ctx do
    UI.refute_text(ctx, ctx.space_ongoing_project.name)
  end

  step :refute_space_paused_projects_are_displayed, ctx do
    UI.refute_text(ctx, ctx.space_paused_project.name)
  end

  step :refute_space_completed_items_are_displayed, ctx do
    ctx
    |> UI.refute_text(ctx.space_closed_project.name)
    |> UI.refute_text(ctx.space_closed_goal.name)
  end

  step :assert_company_members_permissions_visible, ctx do
    UI.assert_text(ctx, "Company Members")
  end

  step :refute_company_members_permissions_visible, ctx do
    UI.refute_text(ctx, "Company Members")
  end

  #
  # Functionality assertions
  #

  step :assert_page_is_space_work_map, ctx do
    UI.assert_page(ctx, Paths.space_work_map_path(ctx.company, ctx.space))
  end

  step :assert_first_milestone_is_displayed, ctx do
    ctx
    |> UI.assert_text(ctx.milestone1.title)
    |> UI.refute_text(ctx.milestone2.title)
  end

  step :assert_second_milestone_is_displayed, ctx do
    ctx
    |> UI.assert_text(ctx.milestone2.title)
    |> UI.refute_text(ctx.milestone1.title)
  end

  step :assert_first_target_is_displayed, ctx do
    ctx
    |> UI.assert_text(ctx.target1.name)
    |> UI.refute_text(ctx.target2.name)
  end

  step :assert_second_target_is_displayed, ctx do
    ctx
    |> UI.assert_text(ctx.target2.name)
    |> UI.refute_text(ctx.target1.name)
  end

  step :assert_project_check_in_is_pending, ctx do
    row_id = UI.testid(["project", ctx.future_project.name])
    UI.assert_text(ctx, "Check-in pending", testid: row_id)
  end

  #
  # Permissions
  #

  step :given_there_is_a_space_with_view_access, ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:view_space, name: "Visible Space", company_permissions: Binding.view_access())
    |> Factory.add_company_member(:member)
    |> Factory.log_in_person(:member)
  end

  step :given_view_space_has_a_goal, ctx do
    Factory.add_goal(ctx, :goal, :view_space, name: "Visible Goal")
  end

  step :given_user_has_view_access_to_general_space, ctx do
    context = Operately.Access.get_context!(group_id: ctx.company.company_space_id)

    Operately.Access.Binder.bind(context, person_id: ctx.member.id, level: Binding.view_access())

    space = Operately.Groups.Group.get!(ctx.member, id: ctx.company.company_space_id)

    assert space.request_info.access_level == Binding.view_access()

    ctx
  end

  step :assert_work_map_not_accessible, ctx do
    ctx
    |> UI.assert_text("404")
    |> UI.assert_text("Page Not Found")
  end

  step :assert_can_add_items_zero_state, ctx do
    ctx
    |> UI.assert_text("Start by adding a goal or project")
    |> UI.assert_has(testid: "add-goal")
    |> UI.assert_has(testid: "add-project")
    |> UI.click(testid: "add-goal")
    |> UI.assert_has(testid: "add-item-modal")
  end

  step :assert_can_add_items, ctx do
    ctx
    |> UI.refute_has(testid: "add-item-modal")
    |> UI.click_text("Add new item")
    |> UI.assert_has(testid: "add-item-modal")
  end

  step :assert_cannot_add_items_zero_state, ctx do
    ctx
    |> UI.assert_text("Nothing here yet.")
    |> UI.refute_text("Start by adding a goal or project")
    |> UI.refute_has(testid: "add-goal")
    |> UI.refute_has(testid: "add-project")
  end

  step :assert_cannot_add_items, ctx do
    ctx
    |> UI.assert_text(ctx.goal.name)
    |> UI.refute_text("Add new item")
  end

  #
  # Hide space permissions
  #

  step :given_there_are_resouces_within_secret_space, ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_company_member(:member)
    |> Factory.add_space(:secret_space, company_permissions: Binding.no_access())
    |> Factory.add_goal(:goal, :secret_space, name: "Secret Goal", champion: :member)
    |> Factory.add_project(:project, :secret_space, name: "Secret Project", champion: :member)
  end

  step :given_there_are_resources_within_visible_space, ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_company_member(:member)
    |> Factory.add_space(:visible_space, company_permissions: Binding.view_access())
    |> Factory.add_goal(:goal, :visible_space, name: "Visible Goal", champion: :member)
    |> Factory.add_project(:project, :visible_space, name: "Visible Project", champion: :member)
  end

  step :given_logged_in_user_cant_see_secret_space, ctx do
    {:error, :not_found} = Operately.Groups.Group.get(ctx.member, id: ctx.secret_space.id)

    UI.login_as(ctx, ctx.member)
  end

  step :given_logged_in_user_can_see_visible_space, ctx do
    {:ok, space} = Operately.Groups.Group.get(ctx.member, id: ctx.visible_space.id)
    assert space.request_info.access_level == Binding.view_access()

    UI.login_as(ctx, ctx.member)
  end

  step :assert_goal_and_project_visible, ctx do
    ctx
    |> UI.assert_text(ctx.goal.name)
    |> UI.assert_text(ctx.project.name)
  end

  step :assert_secret_space_not_visible, ctx do
    UI.refute_text(ctx, ctx.secret_space.name)
  end

  step :assert_space_visible, ctx do
    UI.assert_text(ctx, ctx.visible_space.name)
  end

  #
  # Project templates in Quick Add
  #

  step :setup_work_map_project_templates, ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:product_space, name: "Product Space")
      |> Factory.add_space(:growth_space, name: "Growth Space")

    general_space = Operately.Companies.get_company_space!(ctx.company.id)

    ctx
    |> Map.put(:general, general_space)
    |> Factory.add_project_template(:general_template, :general, name: "General launch kit")
    |> Factory.add_project_template(:product_template, :product_space, name: "Product launch kit")
    |> Factory.add_project_template(:growth_template, :growth_space, name: "Growth playbook")
    |> Factory.add_project_template_milestone(:milestone, :general_template, title: "Kickoff")
    |> Factory.log_in_person(:creator)
  end

  step :setup_company_work_map_with_templates, ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space1, name: "Space 1")
      |> Factory.add_space(:growth_space, name: "Growth Space")
      |> Factory.add_goal(:company_goal1, :space1, name: "Company Goal 1")
      |> Factory.add_project(:company_root_project1, :space1, name: "Company Root Project 1")

    general_space = Operately.Companies.get_company_space!(ctx.company.id)

    ctx
    |> Map.put(:general, general_space)
    |> Factory.add_project_template(:general_template, :general, name: "General launch kit")
    |> Factory.add_project_template(:growth_template, :growth_space, name: "Growth playbook")
    |> Factory.log_in_person(:creator)
  end

  step :setup_empty_space_work_map_with_templates, ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space, name: "Product Space", company_permissions: Binding.view_access())
    |> Factory.add_project_template(:template, :space, name: "Launch kit")
    |> Factory.add_project_template_milestone(:milestone, :template, title: "Kickoff")
    |> Factory.log_in_person(:creator)
  end

  step :open_add_new_item_modal, ctx do
    ctx
    |> UI.click_text("Add new item")
    |> UI.assert_has(testid: "add-item-modal")
  end

  step :select_add_item_type_project, ctx do
    UI.click(ctx, testid: "type-project")
  end

  step :select_add_item_type_goal, ctx do
    UI.click(ctx, testid: "type-goal")
  end

  step :fill_work_map_item_name, ctx, name do
    UI.fill_text_field(ctx, testid: "item-name", with: name)
  end

  step :select_work_map_item_space, ctx, space_name do
    ctx
    |> UI.click(testid: "space-field")
    |> UI.click(testid: UI.testid(["space-field", "search-result", space_name]))
  end

  step :assert_work_map_template_visible, ctx do
    UI.assert_has(ctx, testid: "template")
  end

  step :refute_work_map_template_visible, ctx do
    UI.refute_has(ctx, testid: "template")
  end

  step :select_work_map_template, ctx, name do
    ctx
    |> UI.click(testid: "template")
    |> UI.click_text(name)
  end

  step :refute_work_map_template_option, ctx, name do
    ctx
    |> UI.click(testid: "template")
    |> UI.refute_text(name)
  end

  step :assert_work_map_template_option, ctx, name do
    ctx
    |> UI.click(testid: "template")
    |> UI.assert_text(name)
  end

  step :start_project_template_creation_from_work_map, ctx do
    ctx
    |> UI.click(testid: "template")
    |> UI.click_text("Create a project template")
    |> UI.assert_has(testid: "new-project-template-form")
  end

  step :select_work_map_start_date, ctx, date \\ nil do
    date = date || Date.add(Date.utc_today(), 7)
    UI.select_day_in_date_field(ctx, testid: "startdate", date: date)
  end

  step :submit_work_map_item, ctx do
    ctx
    |> UI.click(testid: "submit")
    |> UI.sleep(300)
  end

  step :submit_work_map_item_without_start_date, ctx do
    ctx
    |> UI.click(testid: "submit")
    |> UI.assert_text("Select a project start date.")
  end

  step :assert_project_created_from_work_map_template, ctx, opts do
    name = Keyword.fetch!(opts, :name)
    milestone = Keyword.get(opts, :milestone)

    ctx
    |> UI.refute_has(testid: "add-item-modal")
    |> UI.assert_text(name)
    |> then(fn ctx ->
      project = wait_until_project_created(name)
      Map.put(ctx, :project, project)
    end)
    |> then(fn ctx ->
      if milestone do
        milestones = Operately.Projects.list_project_milestones(ctx.project)
        assert Enum.any?(milestones, &(&1.title == milestone))
      end

      ctx
    end)
  end

  defp wait_until_project_created(name, attempts \\ [50, 100, 200, 400, 800, 1600, 3200]) do
    case Operately.Repo.get_by(Operately.Projects.Project, name: name) do
      nil when attempts == [] ->
        flunk("Timed out waiting for project #{name} to be created")

      nil ->
        [delay | remaining] = attempts
        :timer.sleep(delay)
        wait_until_project_created(name, remaining)

      project ->
        project
    end
  end
end
