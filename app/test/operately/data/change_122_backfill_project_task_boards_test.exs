defmodule Operately.Data.Change122BackfillProjectTaskBoardsTest do
  use Operately.DataCase

  alias Operately.Data.Change122BackfillProjectTaskBoards, as: Change
  alias Operately.Projects.Milestone
  alias Operately.Tasks.Task
  alias OperatelyWeb.Paths

  alias Operately.Support.DataMigrations.LegacyProject

  setup ctx do
    LegacyProject.restore_deletion_column()

    # Restore the schema this historical backfill ran against; sandbox rollback undoes it.
    Repo.query!("ALTER TABLE projects ADD COLUMN task_statuses jsonb[] DEFAULT '{}', ADD COLUMN tasks_kanban_state jsonb DEFAULT '{}'")
    Repo.query!("ALTER TABLE tasks ALTER COLUMN board_id DROP NOT NULL")

    ctx = ctx |> Factory.setup() |> Factory.add_space(:space) |> Factory.add_project(:project, :space)

    from(p in Change.Project,
      join: b in Change.Board, on: b.project_id == p.id,
      update: [set: [task_statuses: b.task_statuses, tasks_kanban_state: b.tasks_kanban_state]]
    )
    |> Repo.update_all([])

    ctx
  end

  test "copies exact project workflow and ordering, changing only task board references", ctx do
    ctx =
      ctx
      |> Factory.add_project_milestone(:milestone, :project)
      |> Factory.add_project_task(:task, :milestone)
      |> Factory.add_project_task(:root_task, nil, project_id: ctx.project.id)
      |> Factory.add_project_task(:archived_task, :milestone)

    ctx.archived_task |> change(archived_at: ~N[2020-01-01 00:00:00]) |> Repo.update!()
    statuses = [%{"id" => "custom-status", "label" => "Review", "color" => "blue", "value" => "review", "index" => 0, "closed" => false, "legacy" => "preserved"}]
    ordering = %{"review" => [Paths.task_id(ctx.root_task), Paths.task_id(ctx.task)], "legacy" => ["old-id"]}
    timestamps = [inserted_at: ~N[2020-01-01 00:00:00], updated_at: ~N[2021-01-01 00:00:00]]
    from(p in Change.Project, where: p.id == ^ctx.project.id) |> Repo.update_all(set: timestamps ++ [task_statuses: statuses, tasks_kanban_state: ordering])
    from(t in Task, where: t.project_id == ^ctx.project.id) |> Repo.update_all(set: timestamps)
    ctx.milestone |> change(tasks_ordering_state: [Paths.task_id(ctx.task)], tasks_kanban_state: %{"todo" => [Paths.task_id(ctx.archived_task)]}) |> Repo.update!()

    remove_project_boards()
    project_before = Repo.reload!(ctx.project)
    milestone_before = Repo.reload!(ctx.milestone)
    tasks_before = Repo.all(from t in Task, where: t.project_id == ^ctx.project.id)

    assert :ok = Change.run()

    board = Repo.get_by!(Change.Board, project_id: ctx.project.id)
    assert board.space_id == nil
    assert board.name == "Tasks"
    assert board.position == 0
    assert board.archived_at == nil
    assert board.task_statuses == statuses
    assert board.tasks_kanban_state == ordering
    assert board.inserted_at == project_before.inserted_at
    assert board.updated_at == project_before.updated_at
    assert Repo.reload!(ctx.project) == project_before
    assert Repo.reload!(ctx.milestone) == milestone_before

    for task <- tasks_before do
      updated = Repo.reload!(task)
      assert updated.board_id == board.id
      assert %{updated | board_id: nil} == task
    end
  end

  test "includes empty, closed, and soft-deleted projects without changing space boards or tasks", ctx do
    ctx =
      ctx
      |> Factory.add_project(:closed, :space)
      |> Factory.add_project(:deleted, :space)

    ctx = Factory.add_project_task(ctx, :deleted_task, nil, project_id: ctx.deleted.id)
    ctx.closed |> change(status: "closed", closed_at: ~U[2021-01-01 00:00:00Z]) |> Repo.update!()
    LegacyProject.mark_deleted!(ctx.deleted)
    ctx = Factory.create_space_task(ctx, :space_task, :space)
    space_boards = Repo.all(from b in Change.Board, where: not is_nil(b.space_id), order_by: b.id)
    space_task = Repo.reload!(ctx.space_task)

    remove_project_boards()
    assert :ok = Change.run()

    for project <- [ctx.project, ctx.closed, ctx.deleted] do
      assert Repo.get_by!(Change.Board, project_id: project.id).archived_at == nil
    end

    assert Repo.reload!(ctx.deleted_task).board_id == Repo.get_by!(Change.Board, project_id: ctx.deleted.id).id
    assert Repo.reload!(ctx.space_task) == space_task
    assert Repo.all(from b in Change.Board, where: not is_nil(b.space_id), order_by: b.id) == space_boards
  end

  test "statement counts stay constant within a page of mixed project boards", ctx do
    small = [ctx.project | add_projects(ctx, 1)]
    prepare_mixed_boards(ctx, small)
    before = snapshot()
    small_queries = backfill_queries()
    assert_backfilled_projects(small, before)

    extra = add_projects(ctx, 18)
    prepare_mixed_boards(ctx, extra)
    before = snapshot()
    large_queries = backfill_queries()
    assert statement_counts(large_queries) == statement_counts(small_queries)
    assert statement_counts(small_queries) == %{"SELECT" => 4, "INSERT" => 1, "UPDATE" => 1}
    assert_backfilled_projects(small ++ extra, before)

    backfilled = snapshot()
    from(p in Change.Project, where: p.id == ^ctx.project.id) |> Repo.update_all(set: [tasks_kanban_state: %{"changed" => []}])

    assert :ok = Change.run()
    assert snapshot() == backfilled
  end

  test "locks projects in ID order across a full page and a partial page", ctx do
    projects = [ctx.project | add_projects(ctx, 252)]
    prepare_mixed_boards(ctx, projects)
    before = snapshot()

    queries = backfill_queries()

    assert statement_counts(queries) == %{"SELECT" => 6, "INSERT" => 2, "UPDATE" => 2}
    assert [first, second] = Enum.filter(queries, &String.ends_with?(&1.query, "FOR UPDATE"))
    for page <- [first, second], do: assert(page.query =~ ~r/ORDER BY \w+\."id"(?: ASC)? LIMIT \$\d+ FOR UPDATE/)
    assert %{cast_params: [250], num_rows: 250} = first
    cursor = projects |> Enum.map(& &1.id) |> Enum.sort() |> Enum.at(249)
    assert %{cast_params: [^cursor, 250], num_rows: 3} = second
    assert second.query =~ ~r/\."id" > \$\d+/
    assert_backfilled_projects(projects, before)
  end

  test "preserves null legacy workflow and ordering", ctx do
    from(p in Change.Project, where: p.id == ^ctx.project.id) |> Repo.update_all(set: [task_statuses: nil, tasks_kanban_state: nil])

    remove_project_boards()
    assert :ok = Change.run()
    board = Repo.get_by!(Change.Board, project_id: ctx.project.id)
    assert board.task_statuses == nil
    assert board.tasks_kanban_state == nil
  end

  test "validation rejects missing project boards and missing project task assignments", ctx do
    remove_project_boards()
    assert_raise RuntimeError, ~r/Project task board cutover failed/, fn -> Change.validate!() end
    assert :ok = Change.run()
    ctx = Factory.add_project_task(ctx, :task, nil, project_id: ctx.project.id)
    ctx.task |> change(board_id: nil) |> Repo.update!()
    assert_raise RuntimeError, ~r/Project task board cutover failed/, fn -> Change.validate!() end
  end

  test "rejects cross-project task assignments and rolls back writes from all pages", ctx do
    projects = Enum.sort_by([ctx.project | add_projects(ctx, 250)], & &1.id)
    [_, board_owner | _] = projects
    last = List.last(projects)

    ctx = Factory.add_project_task(ctx, :invalid, nil, project_id: board_owner.id)
    prepare_mixed_boards(ctx, projects)
    ctx.invalid |> change(project_id: last.id) |> Repo.update!()
    before = snapshot()

    queries =
      backfill_queries(fn ->
        assert_raise RuntimeError, ~r/Project task board cutover failed/, fn -> Change.run() end
      end)

    assert statement_counts(queries) == %{"SELECT" => 6, "INSERT" => 2, "UPDATE" => 2}
    for query <- queries, String.starts_with?(query.query, ["INSERT ", "UPDATE "]), do: assert(query.num_rows > 0)
    assert snapshot() == before
  end

  test "rejects project tasks assigned to space boards", ctx do
    ctx = Factory.add_project_task(ctx, :task, nil, project_id: ctx.project.id)
    ctx.task |> change(board_id: ctx.space.default_task_board_id) |> Repo.update!()
    assert_raise RuntimeError, ~r/Project task board cutover failed/, fn -> Change.run() end
  end

  test "rejects space tasks assigned to project boards", ctx do
    assert :ok = Change.run()
    ctx = Factory.create_space_task(ctx, :task, :space)
    board = Repo.get_by!(Change.Board, project_id: ctx.project.id)
    ctx.task |> change(board_id: board.id) |> Repo.update!()
    assert_raise RuntimeError, ~r/Project task board cutover failed/, fn -> Change.validate!() end
  end

  test "rejects independently archived project boards", ctx do
    assert :ok = Change.run()
    from(b in Change.Board, where: b.project_id == ^ctx.project.id) |> Repo.update_all(set: [archived_at: ~N[2020-01-01 00:00:00]])
    assert_raise RuntimeError, ~r/Project task board cutover failed/, fn -> Change.validate!() end
  end

  test "schema requires exactly one existing owner and at most one board per project", ctx do
    assert_board_constraint(%{}, "task_boards_requires_owner")
    assert_board_constraint(%{space_id: ctx.space.id, project_id: ctx.project.id}, "task_boards_requires_owner")
    assert_board_constraint(%{project_id: Ecto.UUID.generate()}, "task_boards_project_id_fkey")
    assert_board_constraint(%{project_id: ctx.project.id}, "task_boards_project_id_index")
  end

  test "task board references allow either owner type but reject ambiguous or missing owners", ctx do
    ctx = Factory.add_project_task(ctx, :task, nil, project_id: ctx.project.id)
    board = Repo.get_by!(Change.Board, project_id: ctx.project.id)
    task = ctx.task |> change(board_id: board.id) |> Repo.update!()

    for attrs <- [%{space_id: ctx.space.id}, %{project_id: nil}] do
      assert_raise Ecto.ConstraintError, ~r/tasks_board_requires_owner/, fn ->
        task |> change(attrs) |> Repo.update!(mode: :savepoint)
      end
    end
  end

  test "schema upgrade and rollback preserve populated data and do not invoke the backfill", ctx do
    ctx = Factory.add_project_task(ctx, :task, nil, project_id: ctx.project.id)
    remove_project_boards()
    before = snapshot()
    run_schema_migration(:down)

    assert_raise Ecto.ConstraintError, ~r/tasks_board_requires_space/, fn ->
      ctx.task |> change(board_id: ctx.space.default_task_board_id) |> Repo.update!(mode: :savepoint)
    end

    run_schema_migration(:up)
    assert snapshot() == before
    refute Repo.exists?(from b in Change.Board, where: not is_nil(b.project_id))
    assert Repo.reload!(ctx.task).board_id == nil
  end

  test "schema rollback refuses to discard even empty project boards" do
    assert :ok = Change.run()
    before = snapshot()

    assert_raise Postgrex.Error, ~r/space_id.*null values/, fn ->
      Repo.transaction(fn -> run_schema_migration(:down) end)
    end

    assert snapshot() == before
  end

  test "cutover migration invokes the backfill and its rollback preserves board data", ctx do
    ctx = Factory.add_project_task(ctx, :task, nil, project_id: ctx.project.id)
    remove_project_boards()
    migration = Operately.Repo.Migrations.BackfillProjectTaskBoards

    unless Code.ensure_loaded?(migration), do: Code.require_file("priv/repo/migrations/20261112190103_backfill_project_task_boards.exs")

    Ecto.Migration.Runner.run(Repo, Repo.config(), 20_261_112_190_103, migration, :forward, :up, :up, log: false)
    assert Repo.reload!(ctx.task).board_id == Repo.get_by!(Change.Board, project_id: ctx.project.id).id
    before = snapshot()
    Ecto.Migration.Runner.run(Repo, Repo.config(), 20_261_112_190_103, migration, :forward, :down, :down, log: false)
    assert snapshot() == before
  end

  defp run_schema_migration(direction) do
    migration = Operately.Repo.Migrations.PrepareProjectTaskBoards

    unless Code.ensure_loaded?(migration) do
      Code.require_file("priv/repo/migrations/20261112181313_prepare_project_task_boards.exs")
    end

    Ecto.Migration.Runner.run(Repo, Repo.config(), 20_261_112_181_313, migration, :forward, direction, direction, log: false)
  end

  defp assert_board_constraint(attrs, constraint) do
    board = struct!(Change.Board, Map.merge(%{name: "Tasks", position: 0}, attrs))
    assert_raise Ecto.ConstraintError, ~r/#{constraint}/, fn -> Repo.insert!(board, mode: :savepoint) end
  end

  defp remove_project_boards do
    from(t in Task, where: not is_nil(t.project_id)) |> Repo.update_all(set: [board_id: nil])
    from(b in Change.Board, where: not is_nil(b.project_id)) |> Repo.delete_all()
  end

  defp add_projects(ctx, count) do
    for _ <- 1..count, do: Factory.add_project(ctx, :extra, :space).extra
  end

  defp prepare_mixed_boards(ctx, projects) do
    # Alternate missing and existing boards in ID order so every test page needs inserts.
    tasks =
      for {project, index} <- projects |> Enum.sort_by(& &1.id) |> Enum.with_index() do
        ctx = Factory.add_project_task(ctx, :unassigned, nil, project_id: project.id)
        if rem(index, 2) == 1, do: Factory.add_project_task(ctx, :assigned, nil, project_id: project.id)
        {ctx.unassigned, index}
      end

    unassigned_ids = Enum.map(tasks, fn {task, _} -> task.id end)
    from(t in Task, where: t.id in ^unassigned_ids) |> Repo.update_all(set: [board_id: nil])

    missing_board_ids = for {task, index} <- tasks, rem(index, 2) == 0, do: task.board_id
    from(b in Change.Board, where: b.id in ^missing_board_ids) |> Repo.delete_all()
  end

  defp assert_backfilled_projects(projects, before) do
    backfilled = snapshot()
    boards = Map.new(backfilled[Change.Board], &{&1.project_id, &1})
    tasks = Map.new(backfilled[Task], &{&1.id, &1})

    for project <- projects, do: assert(Map.has_key?(boards, project.id))
    assert before[Change.Board] -- backfilled[Change.Board] == []

    for task <- before[Task] do
      board_id = task.board_id || Map.fetch!(boards, task.project_id).id
      assert Map.fetch!(tasks, task.id) == %{task | board_id: board_id}
    end
  end

  defp backfill_queries(run \\ fn -> assert :ok = Change.run() end) do
    handler_id = {__MODULE__, make_ref()}
    caller = self()

    :telemetry.attach(
      handler_id,
      [:operately, :repo, :query],
      fn _, _, metadata, _ ->
        if self() == caller and String.starts_with?(metadata.query, ["SELECT ", "INSERT ", "UPDATE "]) do
          {:ok, result} = metadata.result
          send(caller, {handler_id, %{query: metadata.query, cast_params: metadata.cast_params, num_rows: result.num_rows}})
        end
      end,
      nil
    )

    try do
      run.()
      collect_queries(handler_id)
    after
      :telemetry.detach(handler_id)
    end
  end

  defp collect_queries(handler_id) do
    receive do
      {^handler_id, query} -> [query | collect_queries(handler_id)]
    after
      0 -> []
    end
  end

  defp statement_counts(queries) do
    Enum.frequencies_by(queries, fn %{query: query} -> query |> String.split(" ", parts: 2) |> hd() end)
  end

  defp snapshot do
    for schema <- [Change.Board, Task, Milestone], into: %{} do
      {schema, Repo.all(from r in schema, order_by: r.id)}
    end
  end
end
