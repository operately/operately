defmodule Operately.Support.Features.GoalDiscussionsSteps do
  use Operately.FeatureCase

  alias Operately.Support.Features.UI
  alias Operately.Support.Features.FeedSteps
  alias Operately.Support.Features.EmailSteps
  alias Operately.Support.Features.NotificationsSteps
  alias Operately.Access.Binding

  import Operately.CompaniesFixtures
  import Operately.GroupsFixtures
  import Operately.PeopleFixtures
  import Operately.GoalsFixtures
  import Ecto.Query

  step :setup, ctx do
    company = company_fixture(%{name: "Test Org", enabled_experimental_features: ["goals"]})
    champion = person_fixture_with_account(%{company_id: company.id, full_name: "John Champion"})
    reviewer = person_fixture_with_account(%{company_id: company.id, full_name: "Leonardo Reviewer"})
    group = group_fixture(champion, %{company_id: company.id, name: "Test Group"})

    goal =
      goal_fixture(champion, %{
        company_id: company.id,
        space_id: group.id,
        champion_id: champion.id,
        reviewer_id: reviewer.id
      })

    {:ok, _} =
      Operately.Groups.add_members(champion, group.id, [
        %{id: reviewer.id, access_level: Binding.comment_access()}
      ])

    ctx = Map.merge(ctx, %{company: company, champion: champion, reviewer: reviewer, group: group, goal: goal})
    ctx = UI.login_based_on_tag(ctx)

    ctx
  end

  step :given_goal_in_secret_space_for_champion, ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_company_member(:champion)
    |> Factory.add_company_member(:reviewer)
    |> Factory.add_space(:secret_space, company_permissions: Binding.no_access())
    |> Factory.add_goal(:secret_goal, :secret_space,
      champion: :champion,
      reviewer: :reviewer
    )
    |> Factory.log_in_person(:champion)
  end

  step :visit_new_discussion_page, ctx do
    UI.visit(ctx, Paths.new_goal_discussion_path(ctx.company, ctx.secret_goal))
  end

  step :assert_goal_discussion_new_navigation_without_space, ctx do
    ctx
    |> UI.assert_has(testid: UI.testid(["nav-item", "Work Map"]))
    |> UI.assert_has(testid: UI.testid(["nav-item", ctx.secret_goal.name]))
    |> UI.assert_has(testid: UI.testid(["nav-item", "Discussions"]))
    |> UI.refute_has(testid: UI.testid(["nav-item", ctx.secret_space.name]))
  end

  step :assert_goal_discussion_navigation_without_space, ctx do
    ctx
    |> UI.assert_has(testid: UI.testid(["nav-item", ctx.secret_goal.name]))
    |> UI.assert_has(testid: UI.testid(["nav-item", "Discussions"]))
    |> UI.refute_has(testid: UI.testid(["nav-item", ctx.secret_space.name]))
  end

  step :start_new_discussion, ctx, params do
    goal_key = Map.get(params, :goal_key, :goal)

    ctx
    |> UI.visit(Paths.goal_path(ctx.company, ctx[goal_key], tab: "discussions"))
    |> UI.click(testid: "start-discussion")
    |> UI.fill(testid: "discussion-title", with: params.title)
    |> UI.fill_rich_text(params.message)
    |> UI.click(testid: "post-discussion")
    |> UI.sleep(300)
  end

  step :assert_discussion_submitted, ctx, params do
    ctx
    |> UI.assert_text(params.title)
    # give it a moment to load the discussion
    |> UI.sleep(100)

    activity = last_activity()
    discussion = last_discussion()

    assert activity != nil
    assert discussion != nil

    assert activity.author_id == ctx.champion.id
    assert discussion.title == params.title

    ctx
  end

  step :assert_discussion_submitted_email_sent, ctx do
    ctx
    |> EmailSteps.assert_activity_email_sent(%{
      where: ctx.goal.name,
      to: ctx.reviewer,
      author: ctx.champion,
      action: "posted: #{last_discussion().title}"
    })
  end

  step :assert_discussion_submitted_feed_posted, ctx do
    ctx
    |> UI.visit(Paths.goal_path(ctx.company, ctx.goal, tab: "activity"))
    |> FeedSteps.assert_feed_item_exists(%{
      author: ctx.champion,
      title: "posted #{last_discussion().title}",
      subtitle: last_discussion().body
    })
  end

  step :assert_discussion_submitted_notification_sent, ctx do
    ctx
    |> UI.login_as(ctx.reviewer)
    |> NotificationsSteps.assert_activity_notification(%{
      author: ctx.champion,
      action: "Posted: #{last_discussion().title}"
    })
  end

  step :edit_discussion, ctx, params do
    ctx
    |> UI.click(testid: "edit")
    |> UI.fill(testid: "discussion-title", with: params.title)
    |> UI.fill_rich_text(params.message)
    |> UI.click(testid: "save")
    |> UI.sleep(100)
  end

  step :assert_discusssion_edited, ctx, params do
    discussion = last_discussion()

    assert String.contains?(discussion.title, params.title)
    assert Jason.encode!(discussion.body) |> String.contains?(params.message)

    ctx
  end

  step :revisit_edited_discussion, ctx, params do
    ctx
    |> UI.assert_text(params.title)
    |> UI.assert_text(params.message)
    |> UI.click(testid: UI.testid(["nav-item", "Discussions"]))
    |> UI.assert_has(testid: "start-discussion")
    |> UI.click_text(params.title)
    |> UI.assert_text(params.message)
    |> UI.assert_has(testid: "edit")
  end

  step :react_and_unsubscribe, ctx do
    ctx
    |> UI.click(css: "[aria-haspopup='dialog']:has(.tabler-icon-mood-plus)")
    |> UI.click(testid: "reaction-👍-button")
    |> UI.assert_has(css: "[data-reaction-item]")
    |> UI.click(testid: "unsubscribe")
    |> UI.assert_has(testid: "subscribe")
  end

  step :revisit_and_assert_interactions, ctx do
    ctx
    |> UI.visit(Paths.goal_discussion_path(ctx.company, last_discussion()))
    |> UI.assert_has(css: "[data-reaction-item]")
    |> UI.assert_has(testid: "subscribe")
  end

  step :comment_on_discussion, ctx, message do
    ctx
    |> UI.login_as(ctx.reviewer)
    |> NotificationsSteps.visit_notifications_page()
    |> UI.click(testid: "notification-item-goal_discussion_creation")
    |> UI.click(testid: "add-comment")
    |> UI.fill_rich_text(message)
    |> UI.click(testid: "post-comment")
    # give it a moment for the comment to be submitted
    |> UI.sleep(500)
  end

  step :assert_comment_submitted, ctx, message do
    comment = last_comment()

    assert comment != nil
    assert comment.author_id == ctx.reviewer.id
    assert Jason.encode!(comment.content) |> String.contains?(message)

    ctx
  end

  step :assert_comment_submitted_email_sent, ctx do
    ctx
    |> EmailSteps.assert_activity_email_sent(%{
      where: ctx.goal.name,
      to: ctx.champion,
      author: ctx.reviewer,
      action: "commented on: #{last_discussion().title}"
    })
  end

  step :assert_comment_submitted_feed_posted, ctx do
    ctx
    |> UI.visit(Paths.goal_path(ctx.company, ctx.goal, tab: "activity"))
    |> FeedSteps.assert_feed_item_exists(%{
      author: ctx.champion,
      title: "commented on #{last_discussion().title}",
      subtitle: last_discussion().body
    })
  end

  step :assert_comment_submitted_notification_sent, ctx do
    ctx
    |> UI.login_as(ctx.champion)
    |> NotificationsSteps.assert_activity_notification(%{
      author: ctx.reviewer,
      action: "Re: #{last_discussion().title}"
    })
  end

  step :leave_comment, ctx, message do
    ctx
    |> UI.click(testid: "add-comment")
    |> UI.fill_rich_text(message)
    |> UI.click(testid: "post-comment")
    |> UI.sleep(300)
    |> UI.refute_has(testid: "post-comment")
    |> then(fn ctx ->
      comment = last_comment()
      Map.put(ctx, :comment, comment)
    end)
  end

  step :delete_comment, ctx, message do
    ctx
    |> UI.assert_text(message)
    |> UI.click(testid: "comment-options")
    |> UI.click(testid: "delete-comment")
    |> UI.sleep(300)
  end

  step :assert_comment_deleted, ctx do
    ctx
    |> UI.refute_has(testid: "comment-#{ctx.comment.id}")
  end

  step :assert_comment_feed_posted_after_deletion, ctx do
    author = ctx.champion

    ctx
    |> UI.visit(Paths.goal_path(ctx.company, ctx.goal, tab: "activity"))
    |> FeedSteps.assert_feed_item_exists(%{
      author: author,
      title: "commented on #{last_discussion().title}"
    })
    |> UI.visit(Paths.space_path(ctx.company, ctx.group))
    |> FeedSteps.assert_feed_item_exists(%{
      author: author,
      title: "commented on #{last_discussion().title} in the #{ctx.goal.name} goal"
    })
    |> UI.visit(Paths.feed_path(ctx.company))
    |> FeedSteps.assert_feed_item_exists(%{
      author: author,
      title: "commented on #{last_discussion().title} in the #{ctx.goal.name} goal"
    })
  end

  step :assert_navigation_shows_space_and_goal, ctx do
    ctx
    |> UI.assert_text(ctx.group.name)
    |> UI.assert_text("Work Map")
    |> UI.assert_text(ctx.goal.name)
  end

  step :navigate_to_goal_from_discussion, ctx do
    UI.click(ctx, testid: UI.testid(["nav-item", "Discussions"]))
  end

  step :assert_goal_discussions_tab, ctx do
    ctx
    |> UI.assert_page(Paths.goal_path(ctx.company, ctx.goal))
    |> UI.assert_text("Discussions")
    |> UI.assert_has(testid: "start-discussion")
  end

  #
  # Helper functions
  #

  defp last_activity do
    query =
      from a in Operately.Activities.Activity,
        where: a.action == "goal_discussion_creation",
        order_by: [desc: a.inserted_at],
        preload: [:author],
        limit: 1

    Operately.Repo.one(query)
  end

  defp last_discussion do
    from(m in Operately.Messages.Message, where: not is_nil(m.goal_id) and m.state == :published, order_by: [desc: m.inserted_at], limit: 1)
    |> Operately.Repo.one!()
  end

  defp last_comment do
    discussion = last_discussion()
    Operately.Updates.list_comments(discussion.id, :message) |> Enum.at(-1)
  end
end
