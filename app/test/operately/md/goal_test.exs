defmodule Operately.MD.GoalTest do
  use Operately.DataCase

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:marketing)
    |> Factory.add_goal(:goal, :marketing)
  end

  test "it renders the goal as a markdown", ctx do
    goal = preload_markdown(ctx.goal)

    rendered = Operately.MD.Goal.render(goal)

    assert rendered =~ "# #{goal.name}"
    assert rendered =~ "Status: #{Operately.Goals.Goal.status(goal)}"
    assert rendered =~ "Progress:"
    assert rendered =~ "Space: #{goal.group.name}"
    assert rendered =~ "Created:"
    assert rendered =~ "Last Updated:"
    assert rendered =~ "Parent Goal: None (Top Level Goal)"
  end

  test "it renders discussions in the markdown", ctx do
    ctx = Factory.add_goal_discussion(ctx, :discussion, :goal, title: "Discussion Title", message: Operately.Support.RichText.rich_text("This is a discussion about the goal."))

    rendered = render_goal(ctx.goal)
    expected_date = Operately.Time.as_date(ctx.discussion.inserted_at) |> Date.to_iso8601()

    assert rendered =~ "## Discussions"
    assert rendered =~ "Discussion Title"
    assert rendered =~ "Posted on: #{expected_date}"
    assert rendered =~ "Author: #{ctx.creator.full_name}"
    assert rendered =~ "This is a discussion about the goal."
  end

  test "it renders the checklist in the markdown", ctx do
    ctx = Factory.add_goal_check(ctx, :check1, :goal, name: "Checklist Item 1", completed: false)
    ctx = Factory.add_goal_check(ctx, :check2, :goal, name: "Checklist Item 2", completed: true)

    rendered = render_goal(ctx.goal)

    assert rendered =~ "## Checklist"
    assert rendered =~ "- [ ] Checklist Item 1"
    assert rendered =~ "- [x] Checklist Item 2"
  end

  test "it includes completion timestamp for completed checklist items", ctx do
    completed_at = ~U[2023-12-15 10:30:00Z]
    ctx = Factory.add_goal_check(ctx, :check1, :goal, name: "Pending Item", completed: false)
    ctx = Factory.add_goal_check(ctx, :check2, :goal, name: "Completed Item", completed: true, completed_at: completed_at)

    rendered = render_goal(ctx.goal)

    assert rendered =~ "## Checklist"
    assert rendered =~ "- [ ] Pending Item"
    assert rendered =~ "- [x] Completed Item (Completed: 2023-12-15)"

    # Ensure the pending item doesn't have a completion timestamp
    refute rendered =~ "Pending Item (Completed:"
  end

  test "it renders discussions", ctx do
    message = Operately.Support.RichText.rich_text("This is a discussion about the goal.")
    ctx = Factory.add_goal_discussion(ctx, :discussion, :goal, title: "Discussion Title", message: message)
    ctx = Factory.add_reactions(ctx, :reaction, :discussion, emoji: "👍")

    rendered = render_goal(ctx.goal)

    assert rendered =~ "## Discussions"
    assert rendered =~ "Discussion Title"
    assert rendered =~ "This is a discussion about the goal."
    assert rendered =~ "#{ctx.creator.full_name}: 👍"
  end

  test "it renders discussion comments", ctx do
    message = Operately.Support.RichText.rich_text("This is a discussion about the goal.")
    for state <- [:draft, :scheduled] do
      Operately.MessagesFixtures.message_fixture(ctx.creator.id, nil, goal_id: ctx.goal.id, state: state, title: "Unpublished discussion")
    end

    comment_content = Operately.Support.RichText.rich_text("Rendered goal discussion comment")
    ctx = Factory.add_goal_discussion(ctx, :discussion, :goal, title: "Discussion Title", message: message)
    ctx = Factory.add_comment(ctx, :comment, :discussion, content: comment_content)
    ctx = Factory.add_reactions(ctx, :reaction, :comment, emoji: "👍")

    rendered = render_goal(ctx.goal)

    assert rendered =~ "## Discussions"
    assert rendered =~ "Discussion Title"
    assert rendered =~ "This is a discussion about the goal."
    assert rendered =~ "## Comments"
    assert rendered =~ "### Comment by #{ctx.creator.full_name} on #{Operately.Time.as_date(ctx.comment.inserted_at) |> Date.to_iso8601()}"
    assert rendered =~ "Rendered goal discussion comment"
    refute rendered =~ "Unpublished discussion"
    assert rendered =~ "#{ctx.creator.full_name}: 👍"

    archived = ctx.goal |> Operately.Repo.soft_delete!() |> render_goal()
    assert archived =~ "Rendered goal discussion comment"
    refute archived =~ "Unpublished discussion"
  end

  test "it renders check-in comments with timestamps in the markdown", ctx do
    comment_content = Operately.Support.RichText.rich_text("Rendered goal check-in comment")
    ctx = Factory.add_goal_update(ctx, :update, :goal, :creator)
    ctx = Factory.preload(ctx, :update, :goal)
    ctx = Factory.add_comment(ctx, :comment, :update, content: comment_content)

    rendered = render_goal(ctx.goal)

    expected_date = Operately.Time.as_date(ctx.comment.inserted_at) |> Date.to_iso8601()

    assert rendered =~ "## Check-ins"
    assert rendered =~ "#### Comments"
    assert rendered =~ "**#{ctx.creator.full_name}** on #{expected_date}:"
    assert rendered =~ "Rendered goal check-in comment"
  end

  test "it renders only published check-ins in descending display-date order", ctx do
    ctx =
      ctx
      |> Factory.add_goal_update(:older, :goal, :creator)
      |> Factory.add_goal_update(:draft, :goal, :creator)
      |> Factory.add_goal_update(:scheduled, :goal, :creator)
      |> Factory.add_goal_update(:newer, :goal, :creator)

    update_check_in(ctx.older, :published, "Older published update", published_at: ~U[2026-01-01 10:00:00Z])
    update_check_in(ctx.draft, :draft, "Draft update")
    update_check_in(ctx.scheduled, :scheduled, "Scheduled update", scheduled_at: ~U[2026-03-01 10:00:00Z])
    update_check_in(ctx.newer, :published, "Newer published update", published_at: ~U[2026-02-01 10:00:00Z])

    ctx = Factory.preload(ctx, :older, :goal)
    ctx = Factory.preload(ctx, :draft, :goal)
    ctx = Factory.preload(ctx, :scheduled, :goal)
    ctx = Factory.preload(ctx, :newer, :goal)
    ctx = Factory.add_comment(ctx, :older_comment, :older, content: Operately.Support.RichText.rich_text("Older comment"))
    ctx = Factory.add_comment(ctx, :draft_comment, :draft, content: Operately.Support.RichText.rich_text("Draft comment"))
    ctx = Factory.add_comment(ctx, :scheduled_comment, :scheduled, content: Operately.Support.RichText.rich_text("Scheduled comment"))
    ctx = Factory.add_comment(ctx, :newer_comment, :newer, content: Operately.Support.RichText.rich_text("Newer comment"))

    rendered = render_goal(ctx.goal)

    assert rendered =~ "Newer published update"
    assert rendered =~ "Older published update"
    assert rendered =~ "Newer comment"
    assert rendered =~ "Older comment"
    refute rendered =~ "Draft update"
    refute rendered =~ "Scheduled update"
    refute rendered =~ "Draft comment"
    refute rendered =~ "Scheduled comment"
    assert before?(rendered, "Newer published update", "Older published update")
  end

  test "it distinguishes unloaded resources from loaded ones", ctx do
    rendered = Operately.MD.Goal.render(ctx.goal)

    assert rendered =~ "Status:"
    assert rendered =~ "Progress:"
    assert rendered =~ "Space: #{ctx.marketing.name}"
    assert rendered =~ "Created:"
    assert rendered =~ "Last Updated:"
    assert rendered =~ "Parent Goal: None (Top Level Goal)"
    assert rendered =~ "Champion:"
    assert rendered =~ "Reviewer:"
    assert rendered =~ "## Targets"
    assert rendered =~ "## Checklist"
    assert rendered =~ "## Check-ins"
  end

  defp render_goal(goal) do
    goal
    |> preload_markdown()
    |> Operately.MD.Goal.render()
  end

  defp update_check_in(update, state, text, timestamps \\ []) do
    attrs = %{state: state, message: Operately.Support.RichText.rich_text(text)} |> Map.merge(Map.new(timestamps))
    update |> Ecto.Changeset.change(attrs) |> Operately.Repo.update!()
  end

  defp before?(text, first, second) do
    {first_position, _} = :binary.match(text, first)
    {second_position, _} = :binary.match(text, second)
    first_position < second_position
  end

  defp preload_markdown(goal) do
    Operately.Repo.preload(goal,
      updates: [:author],
      targets: [],
      checks: [],
      group: [],
      parent_goal: [],
      projects: [],
      champion: [],
      reviewer: []
    )
  end
end
