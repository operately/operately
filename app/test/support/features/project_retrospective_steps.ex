defmodule Operately.Support.Features.ProjectRetrospectiveSteps do
  use Operately.FeatureCase
  alias Operately.Support.Features.ProjectSteps
  alias Operately.Support.Features.FeedSteps
  alias Operately.Support.Features.NotificationsSteps
  alias Operately.Support.Features.EmailSteps
  alias Operately.Access.Binding

  step :setup, ctx do
    ctx
    |> ProjectSteps.create_project(name: "Test Project")
    |> ProjectSteps.setup_contributors()
    |> ProjectSteps.login()
  end

  step :visit_retrospective_page, ctx do
    ctx
    |> UI.visit(Paths.project_path(ctx.company, ctx.project))
    |> UI.find(UI.query(testid: "closed-status-banner"), fn el ->
      el
      |> UI.assert_text("This project was closed on")
      |> UI.click_text("retrospective")
    end)
  end

  step :create_retrospective_in_inaccessible_space, ctx do
    ctx
    |> Factory.add_company_member(:secret_champion)
    |> Factory.add_company_member(:secret_reviewer)
    |> Factory.add_space(:secret_space, company_permissions: Binding.no_access())
    |> Factory.add_project(:secret_project, :secret_space, champion: :secret_champion, reviewer: :secret_reviewer)
    |> Factory.add_project_retrospective(:secret_retrospective, :secret_project, :secret_champion)
    |> then(fn ctx ->
      {:ok, project} = Operately.Projects.update_project(ctx.secret_project, %{status: "closed", closed_at: DateTime.utc_now()})
      %{ctx | secret_project: project}
    end)
    |> Factory.log_in_person(:secret_champion)
  end

  step :visit_secret_retrospective_page, ctx do
    UI.visit(ctx, Paths.project_retrospective_path(ctx.company, ctx.secret_project))
  end

  step :visit_secret_retrospective_edit_page, ctx do
    UI.visit(ctx, Paths.project_retrospective_path(ctx.company, ctx.secret_project) <> "/edit")
  end

  step :assert_view_navigation, ctx do
    space_path = Paths.space_path(ctx.company, ctx.group)
    work_map_path = Paths.space_work_map_path(ctx.company, ctx.group) <> "?tab=projects"
    project_path = Paths.project_path(ctx.company, ctx.project)

    ctx
    |> UI.assert_has(css: "[data-test-id='project-retrospective-navigation'] a[href='#{space_path}']")
    |> UI.assert_has(css: "[data-test-id='project-retrospective-navigation'] a[href='#{work_map_path}']")
    |> UI.assert_has(css: "[data-test-id='project-retrospective-navigation'] a[href='#{project_path}']")
  end

  step :assert_edit_navigation, ctx do
    retrospective_path = Paths.project_retrospective_path(ctx.company, ctx.project)

    ctx
    |> assert_view_navigation()
    |> UI.assert_has(css: "[data-test-id='project-retrospective-navigation'] a[href='#{retrospective_path}']")
  end

  step :assert_view_navigation_without_space, ctx do
    work_map_path = Paths.work_map_path(ctx.company, tab: :projects)
    project_path = Paths.project_path(ctx.company, ctx.secret_project)

    ctx
    |> UI.assert_has(css: "[data-test-id='project-retrospective-navigation'] a[href='#{work_map_path}']")
    |> UI.assert_has(css: "[data-test-id='project-retrospective-navigation'] a[href='#{project_path}']")
    |> UI.refute_has(testid: UI.testid(["nav-item", ctx.secret_space.name]))
  end

  step :assert_edit_navigation_without_space, ctx do
    retrospective_path = Paths.project_retrospective_path(ctx.company, ctx.secret_project)

    ctx
    |> assert_view_navigation_without_space()
    |> UI.assert_has(css: "[data-test-id='project-retrospective-navigation'] a[href='#{retrospective_path}']")
  end

  step :follow_space_navigation, ctx do
    ctx
    |> UI.click(testid: UI.testid(["nav-item", ctx.group.name]))
    |> UI.assert_page(Paths.space_path(ctx.company, ctx.group))
  end

  step :follow_work_map_navigation, ctx, project_key \\ :project do
    work_map_path =
      if project_key == :secret_project do
        Paths.work_map_path(ctx.company, tab: :projects)
      else
        Paths.space_work_map_path(ctx.company, ctx.group) <> "?tab=projects"
      end

    ctx
    |> UI.click(testid: UI.testid(["nav-item", "Work Map"]))
    |> UI.assert_location(work_map_path)
  end

  step :follow_project_navigation, ctx do
    ctx
    |> UI.click(testid: UI.testid(["nav-item", ctx.project.name]))
    |> UI.assert_page(Paths.project_path(ctx.company, ctx.project))
  end

  step :follow_retrospective_navigation, ctx, project_key \\ :project do
    project = Map.fetch!(ctx, project_key)

    ctx
    |> UI.click(testid: UI.testid(["nav-item", "Retrospective"]))
    |> UI.assert_page(Paths.project_retrospective_path(ctx.company, project))
  end

  defdelegate assert_logged_in_contributor_has_edit_access(ctx), to: ProjectSteps

  defdelegate assert_logged_in_contributor_has_comment_access(ctx), to: ProjectSteps

  step :initiate_project_closing, ctx do
    ctx
    |> ProjectSteps.visit_project_page()
    |> UI.find(UI.query(testid: "actions-section"), fn el ->
      UI.click_text(el, "Close project")
    end)
  end

  step :fill_in_retrospective, ctx, params do
    ctx
    |> fill_rich_text("retrospective-notes", params["notes"])
  end

  step :submit_retrospective, ctx do
    ctx
    |> UI.click(testid: "submit")
    |> wait_for_retrospective()
  end

  step :submit_invalid_retrospective, ctx do
    UI.click(ctx, testid: "submit")
  end

  step :edit_project_retrospective, ctx, notes do
    ctx
    |> UI.sleep(200)
    |> UI.click(testid: "project-options-button")
    |> UI.click(testid: "edit-retrospective")
    |> fill_rich_text("retrospective-notes", notes)
  end

  step :assert_project_retrospective_edited, ctx, notes do
    ctx
    |> UI.assert_text(notes)
  end

  step :assert_project_retrospective_posted, ctx, params do
    ctx
    |> UI.click(testid: "tab-activity")
    |> FeedSteps.assert_project_retrospective_posted(author: params["author"])
    |> UI.find(UI.query(testid: "closed-status-banner"), fn el ->
      el
      |> UI.assert_text("This project was closed on")
      |> UI.click_text("retrospective")
    end)
    |> UI.assert_text(params["author"].full_name)
    |> UI.assert_text(params["notes"])
  end

  step :assert_email_sent, ctx do
    email = UI.Emails.last_sent_email()
    assert email.html =~ "We built the thing"

    ctx
    |> EmailSteps.assert_activity_email_sent(%{
      where: ctx.project.name,
      to: ctx.reviewer,
      author: ctx.contributor,
      action: "closed the project and submitted a retrospective"
    })
  end

  step :assert_notification_sent, ctx do
    ctx
    |> UI.login_as(ctx.reviewer)
    |> NotificationsSteps.assert_project_retrospective_sent(author: ctx.contributor)
  end

  step :assert_retrospective_error, ctx do
    ctx |> UI.assert_text("Can't be empty")
  end

  step :leave_comment, ctx, comment do
    ctx
    |> UI.click(testid: "add-comment")
    |> UI.fill_rich_text(comment)
    |> UI.click(testid: "post-comment")
    |> UI.refute_has(testid: "post-comment")
    |> UI.sleep(300)
    |> then(fn ctx ->
      comment = last_comment(ctx)
      Map.put(ctx, :comment, comment)
    end)
  end

  step :assert_comment_present, ctx do
    ctx
    |> UI.assert_text("This is a comment.")
  end

  step :delete_comment, ctx do
    ctx
    |> UI.click(testid: "comment-options")
    |> UI.click(testid: "delete-comment")
    |> UI.sleep(300)
  end

  step :assert_comment_deleted, ctx do
    ctx
    |> UI.refute_has(testid: "comment-#{ctx.comment.id}")
  end

  step :assert_retrospective_comment_visible_on_feed_after_deletion, ctx do
    author = ctx.champion

    ctx
    |> UI.visit(Paths.project_path(ctx.company, ctx.project, tab: "activity"))
    |> UI.assert_feed_item(author, "commented on Retrospective")
    |> UI.visit(Paths.space_path(ctx.company, ctx.group))
    |> UI.assert_feed_item(author, "commented on Retrospective in the #{ctx.project.name} project")
    |> UI.visit(Paths.feed_path(ctx.company))
    |> UI.assert_feed_item(author, "commented on Retrospective in the #{ctx.project.name} project")
  end

  defp fill_rich_text(ctx, testid, content) do
    ctx
    |> UI.find(UI.query(testid: testid), fn el ->
      UI.fill_rich_text(el, content)
    end)
  end

  defp last_comment(ctx) do
    Operately.Updates.list_comments(ctx.retrospective.id, :project_retrospective) |> List.last()
  end

  defp wait_for_retrospective(ctx, attempts \\ [50, 100, 200, 400, 800, 1600, 3200]) do
    case Operately.Projects.Retrospective.get(:system, project_id: ctx.project.id) do
      {:ok, retrospective} ->
        Map.put(ctx, :retrospective, retrospective)

      {:error, _} when attempts == [] ->
        flunk("Timed out waiting for project retrospective to be created")

      {:error, _} ->
        [delay | remaining_attempts] = attempts
        :timer.sleep(delay)
        wait_for_retrospective(ctx, remaining_attempts)
    end
  end
end
