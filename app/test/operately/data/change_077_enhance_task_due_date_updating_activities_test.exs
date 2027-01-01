defmodule Operately.Data.Change077EnhanceTaskDueDateUpdatingActivitiesTest do
  use Operately.DataCase

  alias Operately.Activities.Activity
  alias Operately.Data.Change077EnhanceTaskDueDateUpdatingActivities
  alias Operately.Repo
  alias Operately.Support.QueryCounter

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_project(:project, :space, name: "Test Project")
    |> Factory.add_project_milestone(:project_milestone, :project)
    |> Factory.add_project_task(:task, :project_milestone, name: "Test Task")
  end

  test "adds the task name with one task SELECT for a single activity", ctx do
    activity = create_activity(ctx, %{"task_id" => ctx.task.id})

    assert count_task_selects() == 1
    assert_task_name(activity, ctx.task.name)
  end

  test "backfills names for mixed task IDs with one task SELECT", ctx do
    ctx = Factory.add_project_task(ctx, :other_task, :project_milestone, name: "Other Task")
    first = create_activity(ctx, %{"task_id" => ctx.task.id, "task_name" => "Stale Task"})
    repeated = create_activity(ctx, %{"task_id" => ctx.task.id})
    uppercase = create_activity(ctx, %{"task_id" => String.upcase(ctx.task.id)})
    distinct = create_activity(ctx, %{"task_id" => ctx.other_task.id})
    missing = create_activity(ctx, %{"task_id" => Ecto.UUID.generate()})

    assert count_task_selects() == 1

    assert_task_name(first, ctx.task.name)
    assert_task_name(repeated, ctx.task.name)
    assert_task_name(uppercase, ctx.task.name)
    assert_task_name(distinct, ctx.other_task.name)
    assert_task_name(missing, nil)
  end

  test "writes nil task names with no task SELECT when IDs are nil or absent", ctx do
    nil_id = create_activity(ctx, %{"task_id" => nil})
    absent_id = create_activity(ctx, %{})

    assert count_task_selects() == 0

    assert_task_name(nil_id, nil)
    assert_task_name(absent_id, nil)
  end

  defp count_task_selects do
    {_, counts} = QueryCounter.count_selects(["tasks"], &Change077EnhanceTaskDueDateUpdatingActivities.run/0)

    Map.get(counts, "tasks", 0)
  end

  defp assert_task_name(activity, task_name) do
    assert Repo.reload!(activity).content == Map.put(activity.content, "task_name", task_name)
  end

  defp create_activity(ctx, overrides) do
    content = %{
      "company_id" => ctx.company.id,
      "space_id" => ctx.space.id,
      "project_id" => ctx.project.id,
      "old_due_date" => "2023-01-01",
      "new_due_date" => "2023-02-01"
    }

    Repo.insert!(%Activity{
      action: "task_due_date_updating",
      author_id: ctx.creator.id,
      content: Map.merge(content, overrides)
    })
  end
end
