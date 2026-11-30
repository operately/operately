defmodule Operately.MD.ProjectTest do
  use Operately.DataCase

  alias Operately.Repo

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:marketing)
    |> Factory.add_project(:project, :marketing)
  end

  test "renders timeline editing activities with timestamps", ctx do
    # Create timeline editing activity using Repo.insert like other tests
    {:ok, _timeline_activity} =
      Repo.insert(%Operately.Activities.Activity{
        action: "project_timeline_edited",
        author_id: ctx.creator.id,
        content: %{
          "project_id" => to_string(ctx.project.id),
          "company_id" => ctx.company.id,
          "space_id" => ctx.marketing.id
        },
        inserted_at: ~N[2024-01-15 14:30:00]
      })

    result = render_project(ctx.project)

    assert result =~ "### Timeframe History"
    assert result =~ "**2024-01-15** - #{ctx.creator.full_name} updated the project timeline"
  end

  test "renders published discussion titles and bodies in the markdown", ctx do
    ctx = Factory.add_project_discussion(ctx, :discussion, :project, message: "Published discussion body")
    Operately.MessagesFixtures.message_fixture(ctx.creator.id, nil, project_id: ctx.project.id, state: :draft, title: "Unpublished discussion")

    rendered = render_project(ctx.project)

    assert rendered =~ "## Discussions"
    assert rendered =~ ctx.discussion.title
    assert rendered =~ "Published discussion body"
    assert rendered =~ "Author: #{ctx.creator.full_name}"
    refute rendered =~ "Unpublished discussion"
  end

  test "renders a published discussion whose author was removed", ctx do
    ctx = Factory.add_project_discussion(ctx, :discussion, :project, message: "Discussion body")
    ctx.discussion |> change(author_id: nil) |> Repo.update!()

    rendered = render_project(ctx.project)

    assert rendered =~ ctx.discussion.title
    assert rendered =~ "Discussion body"
    refute rendered =~ "Author:"
  end

  test "it includes timestamps for discussion messages", ctx do
    ctx = Factory.add_project_discussion(ctx, :discussion, :project)

    rendered = render_project(ctx.project)

    # Check that timestamp is included in the discussions section
    assert rendered =~ "Posted on:"

    # Check that the actual date is rendered (using the render_date format)
    expected_date = ctx.discussion.inserted_at |> Operately.Time.as_date() |> Date.to_iso8601()
    assert rendered =~ expected_date
  end

  test "it includes comments on check-ins with timestamps", ctx do
    comment_content = Operately.Support.RichText.rich_text("Rendered project check-in comment")
    ctx = Factory.add_project_check_in(ctx, :check_in, :project, :creator)
    ctx = Factory.preload(ctx, :check_in, :project)
    ctx = Factory.add_comment(ctx, :comment, :check_in, content: comment_content)

    rendered = render_project(ctx.project)

    # Check that the check-in is rendered
    assert rendered =~ "## Check-ins"

    # Check that comments section is included
    assert rendered =~ "#### Comments"

    # Check that the comment author and timestamp are included
    assert rendered =~ ctx.creator.full_name

    # Check that the comment timestamp is rendered
    expected_date = ctx.comment.inserted_at |> Operately.Time.as_date() |> Date.to_iso8601()
    assert rendered =~ expected_date
    assert rendered =~ "Rendered project check-in comment"
  end

  test "it renders check-ins without comments correctly", ctx do
    ctx = Factory.add_project_check_in(ctx, :check_in, :project, :creator)

    rendered = render_project(ctx.project)

    # Check that the check-in is rendered
    assert rendered =~ "## Check-ins"

    # Check that no comments section is included when there are no comments
    refute rendered =~ "#### Comments"
  end

  test "batches comments and authors across published check-ins", ctx do
    ctx =
      ctx
      |> Factory.add_project_check_in(:older, :project, :creator)
      |> Factory.add_project_check_in(:newer, :project, :creator)
      |> Factory.add_project_check_in(:draft, :project, :creator)
      |> Factory.add_comment(:older_comment, :older, content: rich_text("Older check-in comment"))
      |> Factory.add_comment(:newer_comment, :newer, content: rich_text("Newer check-in comment"))
      |> Factory.add_comment(:draft_comment, :draft, content: rich_text("Draft comment"))

    Repo.update!(change(ctx.older, published_at: ~U[2026-01-02 10:00:00Z]))
    Repo.update!(change(ctx.newer, published_at: ~U[2026-01-04 10:00:00Z]))
    Repo.update!(change(ctx.draft, state: :draft, published_at: nil))

    project = prepare_project(ctx.project)
    {rendered, queries} = measure_check_in_queries(fn -> Operately.MD.Project.render(project) end)

    assert Enum.frequencies(queries) == %{comments: 1, authors: 1}
    [_overview, newer, older] = String.split(rendered, "### Check-in on ")
    assert newer =~ "Newer check-in comment"
    refute newer =~ "Older check-in comment"
    assert older =~ "Older check-in comment"
    refute older =~ "Newer check-in comment"
    refute rendered =~ "Draft comment"
  end

  test "preloaded comments are refreshed and ordered for export", ctx do
    ctx =
      ctx
      |> Factory.add_project_check_in(:check_in, :project, :creator)
      |> Factory.add_comment(:late_comment, :check_in, content: rich_text("Previously loaded comment"))

    project = Repo.preload(ctx.project, check_ins: [comments: :author])
    ctx = Factory.add_comment(ctx, :early_comment, :check_in, content: rich_text("Comment added after preload"))
    Repo.update!(change(ctx.early_comment, inserted_at: NaiveDateTime.add(ctx.late_comment.inserted_at, -60)))

    assert Operately.MD.Project.render(project) =~ ~r/Comment added after preload.*Previously loaded comment/s
  end

  test "renders published_at instead of inserted_at for published check-ins", ctx do
    ctx = Factory.add_project_check_in(ctx, :check_in, :project, :creator)

    {:ok, _check_in} =
      Ecto.Changeset.change(ctx.check_in, %{
        inserted_at: ~N[2026-01-01 10:00:00],
        published_at: ~U[2026-01-05 10:00:00Z]
      })
      |> Operately.Repo.update()

    rendered = render_project(ctx.project)

    assert rendered =~ "### Check-in on 2026-01-05"
    refute rendered =~ "### Check-in on 2026-01-01"
  end

  test "it renders milestones in the markdown", ctx do
    ctx = Factory.add_project_milestone(ctx, :milestone, :project)

    rendered = render_project(ctx.project)

    assert rendered =~ "## Milestones"
    assert rendered =~ ctx.milestone.title
    refute rendered =~ "Tasks:"
  end

  test "it includes completion timestamp for completed milestones", ctx do
    ctx = Factory.add_project_milestone(ctx, :milestone, :project)
    ctx = Factory.close_project_milestone(ctx, :milestone)

    rendered = render_project(ctx.project)

    # Check that the milestone is rendered
    assert rendered =~ "## Milestones"
    assert rendered =~ ctx.milestone.title
    assert rendered =~ "Status: done"

    # Check that completion timestamp is included
    assert rendered =~ "Completed:"

    # Check that the actual completion date is rendered
    milestone = Operately.Repo.reload(ctx.milestone)
    expected_date = milestone.completed_at |> Operately.Time.as_date() |> Date.to_iso8601()
    assert rendered =~ expected_date
  end

  test "it does not include completion timestamp for pending milestones", ctx do
    ctx = Factory.add_project_milestone(ctx, :milestone, :project)

    rendered = render_project(ctx.project)

    # Check that the milestone is rendered
    assert rendered =~ "## Milestones"
    assert rendered =~ ctx.milestone.title
    assert rendered =~ "Status: pending"

    # Check that completion timestamp is not included for pending milestones
    refute rendered =~ "Completed:"
  end

  test "it renders parent goal when project is linked to a goal", ctx do
    ctx = Factory.add_goal(ctx, :goal, :marketing, name: "Marketing Goal")
    ctx = Factory.add_project(ctx, :project_with_goal, :marketing, goal: :goal)

    rendered = render_project(ctx.project_with_goal)

    assert rendered =~ "Parent Goal: Marketing Goal"
    refute rendered =~ "Company-wide project"
  end

  test "it renders company-wide project when no goal is linked", ctx do
    rendered = render_project(ctx.project)

    assert rendered =~ "Parent Goal: None (Company-wide project)"
    refute rendered =~ "Parent Goal: Marketing Goal"
  end

  test "it renders project overview information", ctx do
    rendered = render_project(ctx.project)

    assert rendered =~ "# #{ctx.project.name}"
    assert rendered =~ "Status:"
    assert rendered =~ "Progress:"
    assert rendered =~ "Space: #{ctx.marketing.name}"
    assert rendered =~ "Created:"
    assert rendered =~ "Last Updated:"
    assert rendered =~ "Parent Goal: None (Company-wide project)"
  end

  test "it renders tasks grouped by milestone with assignee and due date", ctx do
    ctx =
      ctx
      |> Factory.add_project_milestone(:milestone, :project, title: "Launch")
      |> Factory.add_project_task(:task_one, :milestone, name: "Kick-off meeting")
      |> Factory.add_project_task(:task_two, :milestone, name: "Finalize assets")
      |> Factory.add_company_member(:teammate, name: "Jordan Teammate")
      |> Factory.add_task_assignee(:assignee, :task_one, :teammate)

    rendered = render_project(ctx.project)

    refute rendered =~ "## Tasks"
    assert rendered =~ "## Milestones"
    assert rendered =~ "- #{ctx.milestone.title} (Status: pending)"
    assert rendered =~ "Tasks:"
    assert rendered =~ "- Kick-off meeting | Assigned to: #{ctx.teammate.full_name} | Due: 2024-02-11"
    assert rendered =~ "- Finalize assets | Assigned to: Unassigned | Due: 2024-02-11"
  end

  test "it renders tasks without milestones in a dedicated section", ctx do
    ctx =
      ctx
      |> Factory.add_project_task(:standalone_task, nil, project_id: ctx.project.id, name: "General prep task")

    rendered = render_project(ctx.project)

    assert rendered =~ "## Milestones"
    assert rendered =~ "### Tasks Without Milestone"
    assert rendered =~ "General prep task"
  end

  test "it distinguishes unloaded resources from loaded ones", ctx do
    rendered = Operately.MD.Project.render(ctx.project)

    assert rendered =~ "Status:"
    assert rendered =~ "Progress:"
    assert rendered =~ "Space: #{ctx.marketing.name}"
    assert rendered =~ "Created:"
    assert rendered =~ "Last Updated:"
    assert rendered =~ "Parent Goal: None (Company-wide project)"
    assert rendered =~ "## Contributors"
    assert rendered =~ "## Milestones"
    assert rendered =~ "## Check-ins"
  end

  defp render_project(project) do
    project
    |> prepare_project()
    |> Operately.MD.Project.render()
  end

  defp prepare_project(project) do
    Repo.preload(project, [
      :group,
      :creator,
      :goal,
      :retrospective,
      :milestones,
      [check_ins: [:author]],
      [contributors: [:person]],
      [tasks: [:assigned_people, :milestone]]
    ])
  end

  defp rich_text(text), do: Operately.Support.RichText.rich_text(text)

  defp measure_check_in_queries(fun) do
    handler_id = {__MODULE__, make_ref()}
    caller = self()

    :telemetry.attach(
      handler_id,
      [:operately, :repo, :query],
      fn _, _, metadata, _ ->
        if self() == caller do
          case metadata do
            %{source: "comments", query: query} ->
              unless String.contains?(query, "GROUP BY"), do: send(caller, {handler_id, :comments})

            %{source: "people"} ->
              send(caller, {handler_id, :authors})

            _ ->
              :ok
          end
        end
      end,
      nil
    )

    try do
      result = fun.()
      {result, collect_check_in_queries(handler_id)}
    after
      :telemetry.detach(handler_id)
    end
  end

  defp collect_check_in_queries(handler_id) do
    receive do
      {^handler_id, query_kind} -> [query_kind | collect_check_in_queries(handler_id)]
    after
      0 -> []
    end
  end
end
