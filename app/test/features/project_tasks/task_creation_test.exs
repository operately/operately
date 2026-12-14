defmodule Operately.Features.ProjectTasks.TaskCreationTest do
  use Operately.FeatureCase
  alias Operately.Support.Features.ProjectTasksSteps, as: Steps

  setup ctx, do: Steps.setup(ctx)

  @tag login_as: :contributor

  feature "tasks created on the milestone page keep their order in both lists", ctx do
    titles = ["Review design", "Draft copy", "Publish site"]

    ctx
    |> Steps.assert_contributor_has_edit_access()
    |> Steps.visit_milestone_page()
    |> Steps.add_task_from_milestone_page("Review design")
    |> Steps.assert_task_added("Review design")
    |> Steps.enter_task_on_milestone_page("Draft copy")
    |> Steps.assert_task_added("Draft copy")
    |> Steps.enter_task_on_milestone_page("Publish site")
    |> Steps.assert_task_added("Publish site")
    |> Steps.assert_task_row_order(titles)
    |> Steps.open_task_slide_in("Publish site")
    |> Steps.assert_task_slide_in_open("Publish site")
    |> Steps.visit_project_page()
    |> Steps.go_to_tasks_tab()
    |> Steps.assert_task_row_order(titles)
    |> Steps.visit_project_tasks_tab()
    |> Steps.assert_task_row_order(titles)
    |> Steps.visit_milestone_page()
    |> Steps.assert_task_row_order(titles)
  end

  @tag login_as: :contributor
  feature "a partial saved milestone order takes precedence in both lists", ctx do
    ctx =
      ctx
      |> Factory.add_project_task(:manual_first, :milestone)
      |> Factory.add_project_task(:manual_second, :milestone)
      |> Factory.add_project_task(:unlisted1, :milestone)
      |> Factory.add_project_task(:unlisted2, :milestone)
      |> Factory.add_project_task(:oldest, :milestone)

    for task <- [ctx.unlisted1, ctx.unlisted2] do
      task |> Ecto.Changeset.change(inserted_at: ~N[2026-01-02 09:00:00]) |> Repo.update!()
    end

    ctx.oldest |> Ecto.Changeset.change(inserted_at: ~N[2026-01-01 09:00:00]) |> Repo.update!()
    ordered = [ctx.manual_first, ctx.manual_second]
    {:ok, _} = Operately.Projects.update_milestone(ctx.milestone, %{tasks_ordering_state: Enum.map(ordered, &Paths.task_id/1)})
    tied = Enum.sort_by([ctx.unlisted1, ctx.unlisted2], & &1.id)
    titles = Enum.map(ordered ++ [ctx.oldest | tied], & &1.name)

    ctx
    |> Steps.visit_milestone_page()
    |> Steps.assert_task_row_order(titles)
    |> Steps.visit_project_page()
    |> Steps.go_to_tasks_tab()
    |> Steps.assert_task_row_order(titles)
  end

  @tag login_as: :contributor
  feature "create task from tasks board", ctx do
    next_friday = Operately.Support.Time.next_friday()
    formatted_date = Operately.Support.Time.format_month_day(next_friday)

    attrs = %{
      name: "Task 1",
      assignee: ctx.champion.full_name,
      due_date: next_friday,
      milestone: ctx.milestone.title
    }

    ctx
    |> Steps.assert_contributor_has_edit_access()
    |> Steps.visit_project_page()
    |> Steps.go_to_tasks_tab()
    |> Steps.add_task_from_tasks_board(attrs)
    |> Steps.assert_task_added(attrs.name)
    |> Steps.go_to_task_page()
    |> Steps.assert_assignee(attrs.assignee)
    |> Steps.assert_task_due_date(formatted_date)
    |> Steps.assert_task_milestone(attrs.milestone)
  end

  @tag login_as: :contributor
  feature "create task without assignee", ctx do
    attrs = %{
      name: "My task",
      assignee: nil,
      due_date: Operately.Support.Time.next_friday(),
      milestone: ctx.milestone.title
    }

    ctx
    |> Steps.assert_contributor_has_edit_access()
    |> Steps.visit_project_page()
    |> Steps.go_to_tasks_tab()
    |> Steps.add_task_from_tasks_board(attrs)
    |> Steps.assert_task_added(attrs.name)
    |> Steps.go_to_task_page()
    |> Steps.assert_no_assignee()
  end
end
