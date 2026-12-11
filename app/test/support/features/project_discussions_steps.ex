defmodule Operately.Support.Features.ProjectDiscussionSteps do
  use Operately.FeatureCase
  use Operately.Support.Notifications
  alias Operately.Support.RichText
  alias Operately.Access.Binding

  alias Operately.Support.Features.FeedSteps
  alias Operately.Support.Features.NotificationsSteps
  alias Operately.Support.Features.EmailSteps

  step :setup, ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:marketing)
    |> Factory.add_project(:project, :marketing)
    |> Factory.add_project_reviewer(:reviewer, :project)
    |> Factory.log_in_person(:creator)
  end

  step :given_project_in_secret_space_for_champion, ctx do
    ctx
    |> Factory.add_company_member(:champion)
    |> Factory.add_company_member(:reviewer)
    |> Factory.add_space(:secret_space, company_permissions: Binding.no_access())
    |> Factory.add_project(:secret_project, :secret_space, champion: :champion, reviewer: :reviewer)
    |> Factory.log_in_person(:champion)
  end

  step :given_several_discussions_exist, ctx do
    ctx
    |> Factory.add_project_discussion(:discussion1, :project, title: "Discussion 1", message: "Content for discussion 1")
    |> Factory.add_project_discussion(:discussion2, :project, title: "Discussion 2", message: "Content for discussion 2")
    |> Factory.add_project_discussion(:discussion3, :project, title: "Discussion 3", message: "Content for discussion 3")
  end

  step :visit_project_page, ctx, project_key \\ :project do
    project = Map.fetch!(ctx, project_key)

    ctx |> UI.visit(OperatelyWeb.Paths.project_path(ctx.company, project, tab: "discussions"))
  end

  step :visit_discussion_page, ctx do
    ctx |> UI.visit(OperatelyWeb.Paths.project_discussion_path(ctx.company, ctx.discussion))
  end

  step :assert_discussion_listed, ctx do
    ctx
    |> UI.assert_text("Discussion 1")
    |> UI.assert_text("Discussion 2")
    |> UI.assert_text("Discussion 3")
  end

  step :given_a_discussion_exists, ctx do
    ctx |> Factory.add_project_discussion(:discussion, :project, title: "Existing Discussion", message: "Content for existing discussion")
  end

  step :click_on_discussion, ctx do
    UI.find(ctx, UI.query(testid: "project-discussions-section"), fn ctx ->
      ctx |> UI.click_link("Existing Discussion")
    end)
  end

  step :assert_discussion_page_displayed, ctx do
    ctx
    |> UI.assert_text("Existing Discussion")
    |> UI.assert_text("Content for existing discussion")
  end

  step :assert_project_discussion_new_navigation_without_space, ctx do
    ctx
    |> UI.assert_has(testid: UI.testid(["nav-item", "Work Map"]))
    |> UI.assert_has(testid: UI.testid(["nav-item", ctx.secret_project.name]))
    |> UI.assert_has(testid: UI.testid(["nav-item", "Discussions"]))
    |> UI.refute_has(testid: UI.testid(["nav-item", ctx.secret_space.name]))
  end

  step :assert_project_discussion_navigation_without_space, ctx do
    ctx
    |> UI.assert_has(testid: UI.testid(["nav-item", "Work Map"]))
    |> UI.assert_has(testid: UI.testid(["nav-item", ctx.secret_project.name]))
    |> UI.assert_has(testid: UI.testid(["nav-item", "Discussions"]))
    |> UI.refute_has(testid: UI.testid(["nav-item", ctx.secret_space.name]))
  end

  step :click_new_discussion, ctx do
    ctx |> UI.click(testid: "start-discussion")
  end

  step :fill_in_discussion_title, ctx, title do
    ctx |> UI.fill(testid: "discussion-title", with: title)
  end

  step :fill_in_discussion_content, ctx, content do
    ctx |> UI.fill_rich_text(content)
  end

  step :submit_discussion, ctx do
    ctx |> UI.click(testid: "post-discussion")
  end

  step :assert_discussion_created, ctx, title do
    attempts(ctx, 5, fn ->
      assert Operately.Repo.get_by(Operately.Messages.Message, project_id: ctx.project.id, title: title)

      ctx
    end)
  end

  step :save_as_draft, ctx do
    UI.click(ctx, testid: "save-as-draft")
  end

  step :edit_draft_body, ctx, content do
    ctx
    |> UI.click(testid: "continue-editing")
    |> fill_in_discussion_content(content)
    |> UI.click(testid: "save-changes")
    |> UI.assert_text(content)
  end

  step :discard_draft, ctx, title do
    ctx =
      ctx
      |> UI.click(testid: "continue-editing")
      |> UI.click(testid: "discard-draft")
      |> UI.click(testid: "submit")
      |> UI.assert_has(testid: "start-discussion")
      |> UI.refute_text(title)

    refute Repo.get_by(Operately.Messages.Message, project_id: ctx.project.id, title: title)
    ctx
  end

  step :reopen_unpublished_discussion, ctx, %{title: title, badge: badge} do
    ctx
    |> UI.assert_has(testid: "continue-editing")
    |> UI.refute_has(testid: "share-link")
    |> UI.refute_has(testid: "add-comment")
    |> UI.click(testid: UI.testid(["nav-item", "Discussions"]))
    |> UI.assert_text(badge, testid: "project-discussions-section")
    |> UI.refute_text("1", testid: "tab-discussions")
    |> UI.click_link(title)
    |> UI.assert_has(testid: "continue-editing")
  end

  step :schedule_discussion, ctx, day do
    ctx
    |> UI.click(testid: "post-discussion-options")
    |> UI.click(testid: "schedule-for-later")
    |> choose_schedule_date(day)
    |> submit_discussion()
  end

  step :reschedule_discussion, ctx, day do
    ctx
    |> UI.click(testid: "continue-editing")
    |> UI.click(testid: "edit-schedule")
    |> choose_schedule_date(day)
    |> UI.click(testid: "publish-now")
  end

  defp choose_schedule_date(ctx, day) do
    date = Date.utc_today() |> Date.end_of_month() |> Date.add(day)

    ctx
    |> UI.DateField.select_day_in_inline_calendar(date)
    |> UI.click(testid: "confirm-schedule")
    |> UI.refute_has(testid: "confirm-schedule")
  end

  step :assert_scheduled_for, ctx, day do
    ctx = UI.assert_has(ctx, testid: "continue-editing")
    discussion = Repo.get_by!(Operately.Messages.Message, project_id: ctx.project.id, title: "Launch date")
    assert discussion.state == :scheduled
    assert DateTime.to_date(discussion.scheduled_at) == Date.add(Date.end_of_month(Date.utc_today()), day)
    Map.put(ctx, :discussion, discussion)
  end

  step :return_to_draft, ctx do
    ctx =
      ctx
      |> UI.click(testid: "continue-editing")
      |> UI.click(testid: "publish-now-options")
      |> UI.click(testid: "save-as-draft-option")
      |> UI.assert_has(testid: "continue-editing")

    discussion = Repo.reload!(ctx.discussion)
    assert discussion.state == :draft
    assert is_nil(discussion.scheduled_at)
    assert publication_activity_ids(discussion) == []
    ctx
  end

  step :given_draft_and_scheduled_discussions, ctx do
    ctx
    |> Factory.add_project_discussion(:draft, :project, title: "Private draft", post_as_draft: true)
    |> Factory.add_project_discussion(:discussion, :project,
      title: "Launch date", message: "Launch details", scheduled_at: Operately.Time.days_from_now(1))
  end

  step :assert_hidden_from_reviewer, ctx do
    ctx
    |> login_as_reviewer()
    |> visit_project_page()
    |> UI.assert_has(testid: "start-discussion")
    |> UI.refute_text(ctx.draft.title)
    |> UI.refute_text(ctx.discussion.title)
    |> UI.visit(Paths.project_discussion_path(ctx.company, ctx.draft))
    |> UI.assert_has(css: "[data-test-id='error-page'][data-status='404']")
    |> visit_discussion_page()
    |> UI.assert_has(css: "[data-test-id='error-page'][data-status='404']")
  end

  step :publish_as_author, ctx do
    ctx
    |> UI.login_as(ctx.creator)
    |> visit_project_page()
    |> UI.click_link(ctx.discussion.title)
    |> UI.click(testid: "publish-now")
    |> UI.assert_has(testid: "add-comment")
  end

  step :assert_published_once, ctx do
    import Ecto.Query
    [activity_id] = publication_activity_ids(ctx.discussion)
    recipients = from(n in Operately.Notifications.Notification, where: n.activity_id == ^activity_id, select: n.person_id)
    assert Repo.all(recipients) == [ctx.reviewer.person_id]

    ctx
    |> login_as_reviewer()
    |> visit_project_page()
    |> UI.click_link(ctx.discussion.title)
    |> UI.assert_text("Launch details")
  end

  defp publication_activity_ids(discussion) do
    import Ecto.Query

    from(a in Operately.Activities.Activity,
      where: a.action == "project_discussion_submitted" and a.content["discussion_id"] == ^discussion.id,
      select: a.id
    )
    |> Repo.all()
  end

  step :click_edit_discussion, ctx do
    ctx
    |> UI.click(testid: "edit")
  end

  step :save_discussion_edit, ctx do
    ctx |> UI.click(testid: "post-discussion")
  end

  step :select_no_edit_recipients, ctx do
    ctx
    |> UI.assert_has(css: ~s([data-test-id="subscribe-all"]:checked))
    |> UI.click(testid: "subscribe-no-one")
  end

  step :refute_discussion_edit_notification, ctx do
    assert notifications_count(action: "discussion_editing") == 0
    ctx
  end

  step :assert_discussion_updated, ctx, content do
    attempts(ctx, 5, fn ->
      assert Operately.Repo.reload!(ctx.discussion).body == RichText.rich_text(content)

      ctx
    end)
  end

  step :assert_new_discussion_feed_posted, ctx do
    ctx
    |> UI.visit(Paths.project_path(ctx.company, ctx.project, tab: "activity"))
    |> FeedSteps.assert_feed_item_exists(%{
      author: ctx.creator,
      title: "posted New Discussion"
    })
  end

  step :assert_new_discussion_notification_sent, ctx do
    ctx
    |> login_as_reviewer()
    |> NotificationsSteps.assert_activity_notification(%{
      author: ctx.creator,
      action: "Posted: New Discussion"
    })
  end

  step :assert_new_discussion_email_sent, ctx do
    ctx
    |> EmailSteps.assert_activity_email_sent(%{
      where: ctx.project.name,
      to: ctx.reviewer,
      author: ctx.creator,
      action: "posted: New Discussion"
    })
  end

  step :leave_comment, ctx, comment do
    ctx
    |> UI.click(testid: "add-comment")
    |> UI.fill_rich_text(comment)
    |> UI.click(testid: "post-comment")
    |> UI.sleep(300)
    |> UI.refute_has(testid: "post-comment")
    |> then(fn ctx ->
      comment = last_comment(ctx)
      Map.put(ctx, :comment, comment)
    end)
  end

  step :edit_comment, ctx, content do
    ctx
    |> UI.click(testid: "comment-options")
    |> UI.click(testid: "edit-comment")
    |> UI.fill_rich_text(content)
    |> UI.click(testid: "post-comment")
    |> UI.refute_has(testid: "edit-comment-form")
    |> UI.assert_text(content)
  end

  step :open_comment_link, ctx do
    ctx
    |> UI.visit(Paths.project_discussion_path(ctx.company, ctx.discussion, ctx.comment))
    |> UI.assert_has(css: "[id='#{Paths.comment_id(ctx.comment)}']:target")
  end

  step :return_to_discussion_through_list, ctx do
    ctx
    |> UI.click(testid: UI.testid(["nav-item", "Discussions"]))
    |> click_on_discussion()
    |> UI.assert_text("Updated comment")
    |> UI.refute_text("Original comment")
  end

  step :reopen_discussion_through_list, ctx do
    ctx
    |> UI.click(testid: UI.testid(["nav-item", "Discussions"]))
    |> click_on_discussion()
    |> assert_discussion_page_displayed()
  end

  step :add_discussion_reaction, ctx do
    ctx
    |> UI.click(css: "[aria-haspopup='dialog']:has(.tabler-icon-mood-plus)")
    |> UI.click(testid: "reaction-👍-button")
    |> assert_discussion_reaction()
  end

  step :assert_discussion_reaction, ctx do
    UI.assert_has(ctx, css: "[data-reaction-item]")
  end

  step :remove_discussion_reaction, ctx do
    ctx
    |> UI.click(css: "[data-reaction-item]")
    |> UI.click(css: "[title='Remove reaction']")
    |> assert_no_discussion_reaction()
  end

  step :assert_no_discussion_reaction, ctx do
    UI.refute_has(ctx, css: "[data-reaction-item]")
  end

  step :assert_comment_submitted, ctx, message do
    attempts(ctx, 5, fn ->
      comment = last_comment(ctx)

      assert comment != nil
      assert comment.author_id == ctx.creator.id
      assert comment.content == RichText.rich_text(message)

      ctx
    end)
  end

  step :assert_comment_notification_sent, ctx do
    ctx
    |> login_as_reviewer()
    |> NotificationsSteps.assert_activity_notification(%{
      author: ctx.creator,
      action: "Re: Existing Discussion"
    })
  end

  step :assert_comment_email_sent, ctx do
    ctx
    |> EmailSteps.assert_activity_email_sent(%{
      where: ctx.project.name,
      to: ctx.reviewer,
      author: ctx.creator,
      action: "commented on: Existing Discussion"
    })
  end

  step :assert_comment_feed_posted, ctx do
    ctx
    |> UI.visit(Paths.project_path(ctx.company, ctx.project, tab: "activity"))
    |> FeedSteps.assert_feed_item_exists(%{
      author: ctx.creator,
      title: "posted Existing Discussion"
    })
  end

  step :delete_comment, ctx, comment do
    ctx
    |> UI.assert_text(comment)
    |> UI.click(testid: "comment-options")
    |> UI.click(testid: "delete-comment")
    |> UI.sleep(300)
  end

  step :assert_comment_deleted, ctx do
    ctx
    |> UI.refute_has(testid: "comment-#{Paths.comment_id(ctx.comment)}")
  end

  step :assert_comment_feed_posted_after_deletion, ctx do
    author = ctx.creator
    title = ctx.discussion.title

    ctx
    |> UI.visit(Paths.project_path(ctx.company, ctx.project, tab: "activity"))
    |> UI.assert_feed_item(author, "commented on #{title}")
    |> UI.visit(Paths.space_path(ctx.company, ctx.marketing))
    |> UI.assert_feed_item(author, "commented on #{title} in the #{ctx.project.name} project")
    |> UI.visit(Paths.feed_path(ctx.company))
    |> UI.assert_feed_item(author, "commented on #{title} in the #{ctx.project.name} project")
  end

  #
  # Subscriber permission steps
  #

  step :given_project_with_edit_access_contributor, ctx do
    ctx
    |> Factory.add_space(:space)
    |> Factory.add_space_member(:editor, :space)
    |> Factory.add_project(:project, :space, company_access_level: Binding.no_access(), space_access_level: Binding.edit_access())
  end

  step :given_project_with_comment_access_contributor, ctx do
    ctx
    |> Factory.add_space(:space)
    |> Factory.add_space_member(:commenter, :space)
    |> Factory.add_project(:project, :space, company_access_level: Binding.no_access(), space_access_level: Binding.comment_access())
  end

  step :login_as_editor, ctx do
    ctx |> UI.login_as(ctx.editor)
  end

  step :login_as_commenter, ctx do
    ctx |> UI.login_as(ctx.commenter)
  end

  step :assert_can_edit_subscribers, ctx do
    ctx |> UI.assert_has(testid: "add-remove-subscribers")
  end

  step :assert_cannot_edit_subscribers, ctx do
    ctx |> UI.refute_has(testid: "add-remove-subscribers")
  end

  #
  # Helper functions
  #

  defp last_comment(ctx) do
    Operately.Updates.list_comments(ctx.discussion.id, :message) |> List.last()
  end

  def login_as_reviewer(ctx) do
    person = Map.fetch!(ctx, :reviewer) |> Operately.Repo.preload(:person) |> Map.get(:person)
    ctx |> UI.login_as(person)
  end
end
