defmodule Operately.Support.Features.ProfileSteps do
  use Operately.FeatureCase

  alias Operately.Access.Binding

  import Operately.PeopleFixtures
  import Operately.CompaniesFixtures
  import Operately.GroupsFixtures
  import Operately.GoalsFixtures
  import Operately.ProjectsFixtures

  step :given_a_person_exists_with_manager_reports_and_peers, ctx do
    company = company_fixture()

    manager = person_fixture_with_account(%{company_id: company.id, full_name: "John Coltrane", manager_id: nil})
    person = person_fixture_with_account(%{company_id: company.id, full_name: "Miles Davis", manager_id: manager.id})

    space = group_fixture(manager, %{company_id: company.id})

    {:ok, _} =
      Operately.Groups.add_members(manager, space.id, [
        %{id: person.id, access_level: Operately.Access.Binding.full_access()}
      ])

    report_1 = person_fixture_with_account(%{company_id: company.id, full_name: "Bill Evans", manager_id: person.id})
    report_2 = person_fixture_with_account(%{company_id: company.id, full_name: "Herbie Hancock", manager_id: person.id})
    report_3 = person_fixture_with_account(%{company_id: company.id, full_name: "Chick Corea", manager_id: person.id})

    peer_1 = person_fixture_with_account(%{company_id: company.id, full_name: "Wayne Shorter", manager_id: manager.id})
    peer_2 = person_fixture_with_account(%{company_id: company.id, full_name: "Joe Zawinul", manager_id: manager.id})

    peers = [peer_1, peer_2]
    reports = [report_1, report_2, report_3]

    Map.merge(ctx, %{
      creator: manager,
      person: person,
      manager: manager,
      reports: reports,
      peers: peers,
      company: company,
      space: space
    })
  end

  step :visit_profile_page, ctx, opts \\ [] do
    person =
      case Keyword.fetch(opts, :person_key) do
        {:ok, key} -> Map.fetch!(ctx, key)
        :error -> Keyword.get(opts, :person, ctx.person)
      end

    UI.visit(ctx, Paths.profile_path(ctx.company, person))
  end

  step :visit_profile_edit_page, ctx do
    UI.visit(ctx, Paths.profile_path(ctx.company, ctx.person) <> "/profile/edit")
  end

  step :visit_preferences_page, ctx do
    UI.visit(ctx, Paths.account_path(ctx.company) <> "/settings")
  end

  step :submit_preferences, ctx do
    ctx =
      if Wallaby.Browser.all(ctx.session, UI.query(testid: "product-release-toast-dismiss")) != [] do
        ctx
        |> UI.click(testid: "product-release-toast-dismiss")
        |> UI.refute_has(testid: "product-release-toast")
      else
        ctx
      end

    ctx
    |> UI.scroll_to(testid: "submit")
    |> UI.click(testid: "submit")
    |> UI.assert_has(css: "[role='status'] .text-callout-success-content")
    |> UI.assert_has(css: "button[data-test-id='submit']:not([disabled])")
  end

  step :use_narrow_window, ctx do
    Map.update!(ctx, :session, &Wallaby.Browser.resize_window(&1, 390, 844))
  end

  step :select_german, ctx do
    ctx
    |> UI.click(testid: "language")
    |> UI.click(testid: "language-option-de")
  end

  step :assert_german_account, ctx do
    assert Operately.Repo.reload!(ctx.person).language == "de"

    ctx
    |> UI.assert_text("Mein Konto")
    |> UI.take_screenshot()
  end

  step :assert_german_preference, ctx do
    ctx
    |> UI.assert_has(Wallaby.Query.css("[data-test-id='language']", text: "Deutsch"))
    |> UI.assert_text("Sprache")
    |> UI.take_screenshot()
  end

  step :select_russian, ctx do
    ctx
    |> UI.click(testid: "language")
    |> UI.click(testid: "language-option-ru")
  end

  step :assert_russian_account, ctx do
    assert Operately.Repo.reload!(ctx.person).language == "ru"

    ctx
    |> UI.assert_text("Моя учётная запись")
    |> UI.take_screenshot()
  end

  step :assert_russian_preference, ctx do
    ctx
    |> UI.assert_has(Wallaby.Query.css("[data-test-id='language']", text: "Русский"))
    |> UI.assert_text("Язык")
    |> UI.take_screenshot()
  end

  step :select_spanish, ctx do
    ctx
    |> UI.click(testid: "language")
    |> UI.click(testid: "language-option-es")
  end

  step :assert_spanish_account, ctx do
    assert Operately.Repo.reload!(ctx.person).language == "es"

    ctx
    |> UI.assert_text("Mi cuenta")
    |> UI.take_screenshot()
  end

  step :assert_spanish_preference, ctx do
    ctx
    |> UI.assert_has(Wallaby.Query.css("[data-test-id='language']", text: "Español"))
    |> UI.assert_text("Idioma")
    |> UI.take_screenshot()
  end

  step :select_french, ctx do
    ctx
    |> UI.click(testid: "language")
    |> UI.click(testid: "language-option-fr")
  end

  step :assert_french_account, ctx do
    assert Operately.Repo.reload!(ctx.person).language == "fr"

    ctx
    |> UI.assert_text("Mon compte")
    |> UI.take_screenshot()
  end

  step :assert_french_preference, ctx do
    ctx
    |> UI.assert_has(Wallaby.Query.css("[data-test-id='language']", text: "Français"))
    |> UI.assert_text("Langue")
    |> UI.take_screenshot()
  end

  step :visit_notification_settings_page, ctx do
    UI.visit(ctx, Paths.account_notification_settings_path(ctx.company))
  end

  step :assert_recent_activity_visible, ctx do
    ctx
    |> UI.click(testid: "tab-activity")
    |> UI.assert_has(css: "[data-test-id='profile-feed'] a[href='#{Paths.project_path(ctx.company, ctx.project1)}']")
  end

  step :require_github_contact_method, ctx do
    assert {:ok, _} = Operately.Companies.ContactPolicy.update(ctx.company, [:github])
    ctx
  end

  step :click_update_contact_details_button, ctx do
    button = Wallaby.Query.css("button[data-test-id='add-required-contact-details']", text: "Update contact details")
    UI.click(ctx, button)
  end

  step :assert_github_contact_policy_warning, ctx do
    warning = "contact-policy-profile-reminder"

    ctx =
      ctx
      |> UI.assert_text("GitHub", testid: warning)
      |> UI.refute_text("Add these contact methods to your profile and share them with your company.", testid: warning)
      |> UI.refute_has(testid: "contact-policy-reminder")

    location = ctx.session |> Wallaby.Browser.current_url() |> URI.parse()
    assert location.path == Paths.profile_path(ctx.company, ctx.person) <> "/profile/edit"
    assert location.fragment == "contact-details"
    ctx
  end

  step :add_contact_method, ctx, type: type, value: value do
    option = "type-option-#{type}"

    ctx =
      ctx
      |> UI.click(testid: "add-contact-method")
      |> UI.click(testid: "type")
      |> UI.assert_has(testid: option)
      |> UI.scroll_to(testid: option)

    label = Wallaby.Browser.text(ctx.session, UI.query(testid: option))

    ctx
    |> UI.click(testid: option)
    |> UI.refute_has(testid: option)
    |> UI.assert_text(label, testid: "type")
    |> UI.fill(testid: "value", with: value)
    |> UI.click(css: "[data-test-id='contact-method-form'] [data-test-id='submit']")
    |> UI.refute_has(testid: "contact-method-form")
  end

  step :assert_contact_method_linked, ctx, href: href, value: value do
    ctx
    |> UI.assert_has(Wallaby.Query.css("[data-test-id='profile-contact-details'] a[href='#{href}']", text: value))
    |> UI.refute_has(testid: "add-contact-method")
  end

  step :given_person_about_me, ctx, opts \\ [] do
    person_key = Keyword.get(opts, :person_key, :person)
    content = Keyword.get(opts, :content, "About me")
    person = Map.fetch!(ctx, person_key)

    {:ok, person} = Operately.People.update_person(person, %{description: Operately.Support.RichText.rich_text(content)})

    Map.put(ctx, person_key, person)
  end

  step :assert_about_me_visible, ctx, text: text do
    UI.assert_text(ctx, text)
  end

  step :fill_about_me, ctx, text: text do
    UI.fill_rich_text(ctx, testid: "about-me", with: text)
  end

  step :submit_profile_changes, ctx do
    ctx
    |> UI.click(testid: "submit")
    |> UI.assert_page(Paths.account_path(ctx.company))
  end

  step :assert_manager_visible, ctx do
    UI.assert_text(ctx, ctx.manager.full_name)
  end

  step :assert_reports_visible, ctx do
    Enum.each(ctx.reports, &UI.assert_text(ctx, &1.full_name))
    ctx
  end

  step :assert_peers_visible, ctx do
    Enum.each(ctx.peers, &UI.assert_text(ctx, &1.full_name))
    ctx
  end

  step :click_manager, ctx do
    UI.click(ctx, testid: "person-card-#{OperatelyWeb.Paths.person_id(ctx.manager)}")
  end

  step :assert_on_manager_profile, ctx do
    UI.assert_page(ctx, Paths.profile_path(ctx.company, ctx.manager))
  end

  step :assert_person_listed_as_report_on_manager_profile, ctx do
    UI.assert_text(ctx, ctx.person.full_name)
  end

  step :given_goals_exist_for_person, ctx do
    peer = hd(ctx.peers)

    goal1 =
      goal_fixture(ctx.person, %{
        company_id: ctx.company.id,
        space_id: ctx.company.company_space_id,
        reviewer_id: peer.id,
        name: "Improve support first response time"
      })

    goal2 =
      goal_fixture(ctx.person, %{
        company_id: ctx.company.id,
        space_id: ctx.company.company_space_id,
        champion_id: peer.id,
        reviewer_id: ctx.person.id,
        name: "Increase customer satisfaction"
      })

    Map.merge(ctx, %{goals: [goal1, goal2], goal1: goal1, goal2: goal2})
  end

  step :given_projects_exist_for_person, ctx do
    peer = hd(ctx.peers)

    project1 =
      project_fixture(%{
        company_id: ctx.company.id,
        group_id: ctx.company.company_space_id,
        creator_id: ctx.person.id,
        champion_id: ctx.person.id,
        reviewer_id: peer.id,
        name: "Project 1"
      })

    project2 =
      project_fixture(%{
        company_id: ctx.company.id,
        group_id: ctx.company.company_space_id,
        creator_id: ctx.person.id,
        champion_id: peer.id,
        reviewer_id: ctx.person.id,
        name: "Project 2"
      })

    Map.merge(ctx, %{projects: [project1, project2], project1: project1, project2: project2})
  end

  step :given_task_assigned_to_person, ctx, opts \\ [] do
    task_key = Keyword.get(opts, :task_key, :task)
    project_key = Keyword.get(opts, :project_key, :"#{task_key}_project")
    task_name = Keyword.get(opts, :task_name, "Task #{task_key}")
    project_name = Keyword.get(opts, :project_name, "Project #{task_key}")

    ctx =
      ctx
      |> Map.put(:creator, ctx.person)
      |> Factory.add_project(project_key, :space,
        name: project_name,
        champion: :person,
        reviewer: :manager
      )

    ctx =
      ctx
      |> Factory.add_project_task(task_key, nil,
        name: task_name,
        project_id: ctx[project_key].id
      )
      |> Factory.add_task_assignee(:"#{task_key}_assignee", task_key, :person)

    ctx
  end

  step :given_task_project_is_closed, ctx, opts \\ [] do
    project_key = Keyword.get(opts, :project_key, :task_project)

    ctx
    |> Map.put(:creator, ctx.person)
    |> Factory.close_project(project_key)
  end

  step :given_task_project_is_paused, ctx, opts \\ [] do
    project_key = Keyword.get(opts, :project_key, :task_project)

    ctx
    |> Map.put(:creator, ctx.person)
    |> Factory.pause_project(project_key)
  end

  step :given_task_has_closed_status, ctx, opts \\ [] do
    task_key = Keyword.get(opts, :task_key)
    project_key = Keyword.get(opts, :project_key)

    project = Map.fetch!(ctx, project_key)
    task = Map.fetch!(ctx, task_key)

    closed_status = Enum.find(Operately.Projects.Project.task_statuses(project), & &1.closed)

    assert closed_status

    {:ok, task} =
      Operately.Tasks.update_task(task, %{
        task_status: status_to_map(closed_status)
      })

    Map.put(ctx, task_key, task)
  end

  step :given_goal_with_user_as_reviewer_exists, ctx do
    Factory.add_goal(ctx, :goal, :space,
      name: "Improve support first response time",
      reviewer: :person,
      champion: :manager
    )
  end

  step :given_project_with_user_as_reviewer_exists, ctx do
    Factory.add_project(ctx, :project, :space,
      name: "Deploy new feature",
      reviewer: :person,
      champion: :manager
    )
  end

  step :given_a_goal_is_closed, ctx, opts \\ [] do
    goal_key = Keyword.get(opts, :goal_key, :goal1)

    Factory.close_goal(ctx, goal_key)
  end

  step :given_a_project_is_closed, ctx, opts \\ [] do
    project_key = Keyword.get(opts, :project_key, :project1)

    Factory.close_project(ctx, project_key)
  end

  step :given_a_project_is_paused, ctx, opts \\ [] do
    project_key = Keyword.get(opts, :project_key, :project1)

    Factory.pause_project(ctx, project_key)
  end

  step :login_as_another_person, ctx do
    ctx = Factory.add_company_member(ctx, :other_person)

    Operately.Support.Features.UI.login_as(ctx, ctx.other_person)
  end

  step :click_about_tab, ctx do
    UI.click(ctx, testid: "tab-about")
  end

  step :click_reviewing_tab, ctx do
    UI.click(ctx, testid: "tab-reviewing")
  end

  step :click_assigned_tab, ctx do
    UI.click(ctx, testid: "tab-assigned")
  end

  step :click_tasks_tab, ctx do
    UI.click(ctx, testid: "tab-tasks")
  end

  step :click_completed_tab, ctx do
    UI.click(ctx, testid: "tab-completed")
  end

  step :click_paused_tab, ctx do
    UI.click(ctx, testid: "tab-paused")
  end

  step :assert_assignments_email_enabled, ctx do
    ctx
    |> UI.assert_has(testid: "disable-assignments-email-toggle")
  end

  step :disable_assignments_email, ctx do
    ctx
    |> UI.click(testid: "disable-assignments-email-toggle")
    |> UI.sleep(100)
    |> UI.click(testid: "save-notification-settings")
    |> UI.assert_has(testid: "my-account-page")
  end

  step :enable_assignments_email, ctx do
    ctx
    |> UI.click(testid: "enable-assignments-email-toggle")
    |> UI.sleep(100)
    |> UI.click(testid: "save-notification-settings")
    |> UI.assert_has(testid: "my-account-page")
  end

  step :assert_person_not_in_assignments_cron, ctx do
    people = OperatelyEmail.Cron.Assignments.people_who_want_assignment_emails()

    refute Enum.any?(people, fn person -> person.id == ctx.person.id end)

    ctx
  end

  step :assert_person_in_assignments_cron, ctx do
    people = OperatelyEmail.Cron.Assignments.people_who_want_assignment_emails()

    assert Enum.any?(people, fn person -> person.id == ctx.person.id end)

    ctx
  end

  step :assert_assinged_goals_and_projects_visible, ctx do
    ctx
    |> UI.assert_text(Enum.at(ctx.goals, 0).name)
    |> UI.assert_text(Enum.at(ctx.projects, 0).name)
  end

  step :assert_reviewing_goals_and_projects_visible, ctx do
    ctx
    |> UI.assert_text(Enum.at(ctx.goals, 1).name)
    |> UI.assert_text(Enum.at(ctx.projects, 1).name)
  end

  step :refute_assinged_goals_and_projects_visible, ctx do
    ctx
    |> UI.refute_text(Enum.at(ctx.goals, 0).name)
    |> UI.refute_text(Enum.at(ctx.projects, 0).name)
  end

  step :refute_reviewing_goals_and_projects_visible, ctx do
    ctx
    |> UI.refute_text(Enum.at(ctx.goals, 1).name)
    |> UI.refute_text(Enum.at(ctx.projects, 1).name)
  end

  step :assert_only_completed_goals_and_projects_visible, ctx do
    ctx
    |> UI.assert_text(ctx.goal1.name)
    |> UI.assert_text(ctx.project1.name)
    |> UI.refute_text(ctx.goal2.name)
    |> UI.refute_text(ctx.project2.name)
  end

  step :assert_only_paused_project_visible, ctx do
    ctx
    |> UI.assert_text(ctx.project1.name)
    |> UI.refute_text(ctx.project2.name)
    |> UI.refute_text(ctx.goal1.name)
    |> UI.refute_text(ctx.goal2.name)
  end

  step :assert_item_visible, ctx, name: name do
    UI.assert_text(ctx, name)
  end

  step :refute_item_visible, ctx, name: name do
    UI.refute_text(ctx, name)
  end

  step :assert_assigned_on_column_visible, ctx do
    UI.assert_text(ctx, "Assigned On")
  end

  step :refute_assigned_on_column_visible, ctx do
    UI.refute_text(ctx, "Assigned On")
  end

  step :given_space_task_assigned_to_person, ctx, task_name: task_name do
    ctx
    |> Map.put(:creator, ctx.person)
    |> Factory.create_space_task(:space_task, :space, name: task_name)
    |> Factory.add_task_assignee(:space_task_assignee, :space_task, :person)
  end

  step :given_space_task_is_completed, ctx do
    board = Operately.Repo.get!(Operately.Tasks.TaskBoard, ctx.space_task.board_id)
    closed_status = Enum.find(board.task_statuses, & &1.closed)
    {:ok, task} = Operately.Tasks.update_task(ctx.space_task, %{task_status: status_to_map(closed_status)})

    %{ctx | space_task: task}
  end

  step :visit_profile_task_link, ctx, task_key do
    task_id = Paths.task_id(Map.fetch!(ctx, task_key))
    query = URI.encode_query(tab: "tasks", taskId: task_id)
    UI.visit(ctx, Paths.profile_path(ctx.company, ctx.person) <> "?" <> query)
  end

  step :assert_project_task_page_open, ctx, task_name: task_name do
    ctx
    |> UI.assert_page(Paths.task_path(ctx.company, ctx.task))
    |> UI.assert_text(task_name, testid: "task-name")
  end

  step :assert_space_task_board_open, ctx, task_name: task_name do
    task = ctx.space_task
    path = Paths.create_path([Paths.company_id(ctx.company), "spaces", Paths.space_id(task.space_id), "boards", Operately.ShortUuid.encode!(task.board_id)])

    ctx
    |> UI.assert_location(path <> "?taskId=#{Paths.task_id(task)}")
    |> UI.assert_has(testid: "task-slide-in")
    |> UI.assert_text(task_name, testid: "task-name")
  end

  step :click_task, ctx, task_name: task_name do
    # A new drawer for each loading state replays the entrance animation.
    Wallaby.Browser.execute_script(ctx.session, """
    window.taskDrawerMounts = 0;
    window.taskDrawerObserver = new MutationObserver(records => {
      for (const record of records) {
        for (const node of record.addedNodes) {
          if (node.matches?.('[data-test-id="task-slide-in"]')) window.taskDrawerMounts++;
        }
      }
    });
    window.taskDrawerObserver.observe(document.body, {childList: true, subtree: true});
    """)

    UI.click_link(ctx, task_name)
  end

  step :close_task_and_assert_back_on_profile, ctx, task_name: task_name do
    ctx
    |> UI.find([testid: "slide-in-close-button"], &UI.send_keys(&1, [:enter]))
    |> UI.refute_has(testid: "task-slide-in")
    |> UI.assert_page(Paths.profile_path(ctx.company, ctx.person))
    |> UI.assert_text(task_name)
  end

  step :assert_task_slide_in_open, ctx, task_name: task_name, parent: parent do
    parent_path =
      case parent do
        :task_project -> Paths.project_path(ctx.company, ctx.task_project)
        :space -> Paths.space_work_map_path(ctx.company, ctx.space)
      end

    parent_link = Wallaby.Query.css("a[href='#{parent_path}']", text: ctx[parent].name)

    ctx
    |> UI.assert_has(testid: "task-slide-in")
    |> UI.find([testid: "task-slide-in"], fn ctx ->
      ctx
      |> UI.assert_text(task_name)
      |> UI.assert_has(parent_link)
    end)

    UI.execute("assert_single_task_drawer", ctx, fn session ->
      Wallaby.Browser.execute_script(session, "window.taskDrawerObserver.disconnect(); return window.taskDrawerMounts", fn mounts ->
        assert mounts == 1
      end)
    end)
  end

  defp status_to_map(status) do
    %{
      id: status.id,
      label: status.label,
      color: status.color,
      index: status.index,
      value: status.value,
      closed: status.closed
    }
  end

  #
  # Permissions
  #

  step :given_task_and_project_assigned_to_person, ctx do
    ctx
    |> Factory.add_space(:secret_space, company_permissions: Binding.no_access())
    |> Factory.add_project(:project, :secret_space, champion: :person)
    |> Factory.add_project_milestone(:milestone, :project)
    |> Factory.add_project_task(:task, :milestone)
    |> Factory.add_task_assignee(:task_assignee, :task, :person)
  end

  step :given_person_is_member_of_space, ctx do
    {:ok, _} =
      Operately.Operations.GroupMembersAdding.run(ctx.creator, ctx.secret_space.id, [
        %{id: ctx.person.id, access_level: Binding.view_access()}
      ])

    ctx
  end

  step :assert_person_cant_see_space, ctx do
    {:error, :not_found} = Operately.Groups.Group.get(ctx.person, id: ctx.secret_space.id)

    UI.login_as(ctx, ctx.person)
  end

  step :assert_person_can_see_space, ctx do
    {:ok, space} = Operately.Groups.Group.get(ctx.person, id: ctx.secret_space.id)
    assert space.request_info.access_level == Binding.view_access()

    UI.login_as(ctx, ctx.person)
  end

  step :assert_project_task_context, ctx do
    ctx
    |> UI.assert_text(ctx.task.name)
    |> UI.assert_text(ctx.project.name)
    |> UI.refute_text(ctx.secret_space.name)
  end

  step :assert_project_space_hidden, ctx do
    ctx
    |> UI.assert_text(ctx.project.name)
    |> UI.refute_text(ctx.secret_space.name)
  end

  step :assert_project_space_visible, ctx do
    ctx
    |> UI.assert_text(ctx.project.name)
    |> UI.assert_text(ctx.secret_space.name)
  end
end
