defmodule Operately.Data.Change073PopulateTasksOrderingStateTest do
  use Operately.DataCase

  alias Operately.Projects.Milestone
  alias Operately.Tasks.Task
  alias Operately.Repo
  alias Operately.Data.Change073PopulateTasksOrderingState
  alias OperatelyWeb.Paths

  setup ctx do
    # This migration predates required task boards.
    Repo.query!("ALTER TABLE tasks ALTER COLUMN board_id DROP NOT NULL")

    ctx
    |> Factory.setup()
  end

  test "populates tasks_ordering_state for milestones with tasks", ctx do
    ctx = Factory.add_space(ctx, :space)
    ctx = Factory.add_project(ctx, :project, :space)
    ctx = Factory.add_project_milestone(ctx, :milestone, :project)

    task1 = create_test_task(ctx.creator, ctx.milestone, "First Task")
    :timer.sleep(10) # Ensure different inserted_at times
    task2 = create_test_task(ctx.creator, ctx.milestone, "Second Task")
    :timer.sleep(10)
    task3 = create_test_task(ctx.creator, ctx.milestone, "Third Task")

    reset_milestone_ordering_state(ctx.milestone)

    Change073PopulateTasksOrderingState.run()

    updated_milestone = Repo.get!(Milestone, ctx.milestone.id)
    expected_task_ids = [OperatelyWeb.Paths.task_id(task1), OperatelyWeb.Paths.task_id(task2), OperatelyWeb.Paths.task_id(task3)]
    assert updated_milestone.tasks_ordering_state == expected_task_ids
  end

  test "handles milestones without tasks", ctx do
    ctx = Factory.add_space(ctx, :space)
    ctx = Factory.add_project(ctx, :project, :space)
    ctx = Factory.add_project_milestone(ctx, :milestone, :project)

    reset_milestone_ordering_state(ctx.milestone)

    Change073PopulateTasksOrderingState.run()

    updated_milestone = Repo.get!(Milestone, ctx.milestone.id)
    assert updated_milestone.tasks_ordering_state == []
  end

  test "skips milestones that already have tasks_ordering_state populated", ctx do
    ctx = Factory.add_space(ctx, :space)
    ctx = Factory.add_project(ctx, :project, :space)
    ctx = Factory.add_project_milestone(ctx, :milestone, :project)

    task = create_test_task(ctx.creator, ctx.milestone, "Test Task")

    # Manually set a different ordering state
    custom_ordering = ["t-1", "t-2", OperatelyWeb.Paths.task_id(task)]
    Repo.update_all(
      from(m in Milestone, where: m.id == ^ctx.milestone.id),
      set: [tasks_ordering_state: custom_ordering]
    )

    Change073PopulateTasksOrderingState.run()

    updated_milestone = Repo.get!(Milestone, ctx.milestone.id)
    assert updated_milestone.tasks_ordering_state == custom_ordering
  end

  test "uses one select and one update for one or several eligible milestones in a batch", ctx do
    ctx =
      ctx
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_milestone(:missing_ordering, :project)

    later_task = create_test_task(ctx.creator, ctx.missing_ordering, "Later Task", ~N[2025-08-14 09:00:02.000000])
    earlier_task = create_test_task(ctx.creator, ctx.missing_ordering, "Earlier Task", ~N[2025-08-14 09:00:01.000000])
    expected_ordering = [Paths.task_id(earlier_task), Paths.task_id(later_task)]
    reset_milestone_ordering_state(ctx.missing_ordering)

    single_milestone_queries = count_backfill_queries()
    assert Repo.reload!(ctx.missing_ordering).tasks_ordering_state == expected_ordering

    ctx =
      ctx
      |> Factory.add_project_milestone(:empty_ordering, :project)
      |> Factory.add_project_milestone(:no_tasks, :project)
      |> Factory.add_project_milestone(:existing_ordering, :project)

    unordered_task = create_test_task(ctx.creator, ctx.empty_ordering, "Unordered Task")
    existing_task = create_test_task(ctx.creator, ctx.existing_ordering, "Existing Task")
    existing_ordering = ["custom-task-id", Paths.task_id(existing_task)]

    reset_milestone_ordering_state(ctx.missing_ordering)
    set_milestone_ordering_state(ctx.empty_ordering, [])
    reset_milestone_ordering_state(ctx.no_tasks)
    set_milestone_ordering_state(ctx.existing_ordering, existing_ordering)

    assert count_backfill_queries() == single_milestone_queries
    assert single_milestone_queries == %{select: 1, update: 1}
    assert Repo.reload!(ctx.missing_ordering).tasks_ordering_state == expected_ordering
    assert Repo.reload!(ctx.empty_ordering).tasks_ordering_state == [Paths.task_id(unordered_task)]
    assert Repo.reload!(ctx.no_tasks).tasks_ordering_state == []
    assert Repo.reload!(ctx.existing_ordering).tasks_ordering_state == existing_ordering
  end

  test "updates all 251 eligible milestones in two batches", ctx do
    ctx = ctx |> Factory.add_space(:space) |> Factory.add_project(:project, :space)

    milestone_ids =
      for index <- 1..251 do
        ctx = Factory.add_project_milestone(ctx, :milestone, :project, title: "Milestone #{index}")
        ctx.milestone.id
      end

    milestones = from(m in Milestone, where: m.id in ^milestone_ids)
    Repo.update_all(milestones, set: [tasks_ordering_state: nil])

    assert count_backfill_queries() == %{select: 1, update: 2}
    assert Repo.all(from(m in milestones, select: m.tasks_ordering_state)) == List.duplicate([], 251)
  end

  test "processes all milestones in a single transaction", ctx do
    ctx = Factory.add_space(ctx, :space)
    ctx = Factory.add_project(ctx, :project, :space)

    milestones_and_tasks = Enum.map(1..5, fn i ->
      ctx = Factory.add_project_milestone(ctx, :"milestone#{i}", :project)
      milestone = ctx[:"milestone#{i}"]

      tasks = Enum.map(1..3, fn j ->
        create_test_task(ctx.creator, milestone, "M#{i} Task #{j}")
      end)

      {milestone, tasks}
    end)

    # Clear all ordering states
    milestone_ids = Enum.map(milestones_and_tasks, fn {milestone, _} -> milestone.id end)
    Repo.update_all(
      from(m in Milestone, where: m.id in ^milestone_ids),
      set: [tasks_ordering_state: nil]
    )

    Change073PopulateTasksOrderingState.run()

    Enum.each(milestones_and_tasks, fn {milestone, tasks} ->
      updated_milestone = Repo.get!(Milestone, milestone.id)
      expected_task_ids = Enum.map(tasks, &OperatelyWeb.Paths.task_id/1)
      assert updated_milestone.tasks_ordering_state == expected_task_ids
    end)
  end

  defp create_test_task(creator, milestone, name, inserted_at \\ nil) do
    Repo.insert!(%Task{
      name: name,
      description: %{"message" => "Test task description"},
      creator_id: creator.id,
      milestone_id: milestone.id,
      project_id: milestone.project_id,
      status: "todo",
      inserted_at: inserted_at
    })
  end

  defp reset_milestone_ordering_state(milestone) do
    set_milestone_ordering_state(milestone, nil)
  end

  defp set_milestone_ordering_state(milestone, ordering) do
    Repo.update_all(
      from(m in Milestone, where: m.id == ^milestone.id),
      set: [tasks_ordering_state: ordering]
    )
  end

  defp count_backfill_queries do
    handler_id = {__MODULE__, make_ref()}
    caller = self()

    :ok =
      :telemetry.attach(
        handler_id,
        [:operately, :repo, :query],
        fn _, _, metadata, _ ->
          if self() == caller do
            case String.trim_leading(metadata.query) do
              "SELECT " <> _ -> send(caller, {handler_id, :select})
              "UPDATE " <> _ -> send(caller, {handler_id, :update})
              _ -> :ok
            end
          end
        end,
        nil
      )

    try do
      Change073PopulateTasksOrderingState.run()
    after
      :telemetry.detach(handler_id)
    end

    handler_id |> collect_queries() |> Enum.frequencies()
  end

  defp collect_queries(handler_id) do
    receive do
      {^handler_id, statement} -> [statement | collect_queries(handler_id)]
    after
      0 -> []
    end
  end
end
