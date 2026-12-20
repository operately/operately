defmodule Operately.Data.Change126PurgeDeletedProjectMilestonesTest do
  use Operately.DataCase

  alias Operately.Notifications.SubscriptionList
  alias Operately.Search.{Entry, SourceIndexer}
  alias OperatelyWeb.Paths

  test "purges marked milestones and their children while preserving other work and its ordering", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_milestone(:removed, :project)
      |> Factory.add_project_milestone(:kept, :project)
      |> Factory.add_project_task(:removed_task, :removed)
      |> Factory.add_project_task(:kept_task, :kept)

    comment = Operately.CommentsFixtures.comment_fixture(ctx.creator, %{entity_id: ctx.removed_task.id, entity_type: :project_task})
    ctx = ctx |> Map.put(:comment, comment) |> Factory.add_reactions(:reaction, :comment)

    assert {:ok, _} = SourceIndexer.sync_all("milestone", [ctx.removed.id, ctx.kept.id])
    assert {:ok, _} = SourceIndexer.sync_all("task", [ctx.removed_task.id, ctx.kept_task.id])
    removed_entries = for owner <- [ctx.removed, ctx.removed_task], do: Repo.get_by!(Entry, source_id: owner.id)
    removed_lists = for owner <- [ctx.removed, ctx.removed_task], do: Repo.get!(SubscriptionList, owner.subscription_list_id)

    board = set_ordering(ctx.project, [ctx.removed, ctx.kept], [ctx.kept_task, ctx.removed_task])

    migrate(:down)
    mark_milestones_deleted([ctx.removed])

    assert [query] = migrate_up_task_selects()
    assert query =~ "FOR UPDATE"

    for record <- [ctx.removed, ctx.removed_task, ctx.comment, ctx.reaction] ++ removed_entries ++ removed_lists, do: refute(Repo.reload(record))

    for owner <- [ctx.kept, ctx.kept_task] do
      assert Repo.reload(owner)
      assert Repo.get_by(Entry, source_id: owner.id)
      assert Repo.get(SubscriptionList, owner.subscription_list_id)
    end

    assert Repo.reload!(ctx.project).milestones_ordering_state == [Paths.milestone_id(ctx.kept)]
    assert Repo.reload!(board).tasks_kanban_state == %{"todo" => [Paths.task_id(ctx.kept_task)]}
  end

  test "uses one locked task lookup across projects and cleans up milestones without tasks", ctx do
    ctx = ctx |> Factory.setup() |> Factory.add_space(:space)

    projects =
      for name <- ["First project", "Second project"] do
        ctx =
          ctx
          |> Factory.add_project(:project, :space, name: name)
          |> Factory.add_project_milestone(:removed, :project)
          |> Factory.add_project_milestone(:removed_without_tasks, :project)
          |> Factory.add_project_milestone(:kept, :project)
          |> Factory.add_project_milestone(:other_kept, :project)
          |> Factory.add_project_task(:removed_task, :removed)
          |> Factory.add_project_task(:kept_task, :kept)
          |> Factory.add_project_task(:other_kept_task, :other_kept)

        board = set_ordering(ctx.project, [ctx.other_kept, ctx.removed, ctx.kept, ctx.removed_without_tasks], [ctx.kept_task, ctx.removed_task, ctx.other_kept_task])
        Map.put(ctx, :board, board)
      end

    migrate(:down)
    projects |> Enum.flat_map(&[&1.removed, &1.removed_without_tasks]) |> mark_milestones_deleted()

    assert [query] = migrate_up_task_selects()
    assert query =~ "FOR UPDATE"

    for ctx <- projects do
      refute Repo.reload(ctx.removed)
      refute Repo.reload(ctx.removed_without_tasks)
      refute Repo.reload(ctx.removed_task)
      for record <- [ctx.kept, ctx.other_kept, ctx.kept_task, ctx.other_kept_task], do: assert(Repo.reload(record))

      assert Repo.reload!(ctx.project).milestones_ordering_state == [Paths.milestone_id(ctx.other_kept), Paths.milestone_id(ctx.kept)]
      assert Repo.reload!(ctx.board).tasks_kanban_state == %{"todo" => [Paths.task_id(ctx.kept_task), Paths.task_id(ctx.other_kept_task)]}
    end
  end

  test "skips the task lookup when there are no deleted milestones" do
    migrate(:down)

    assert migrate_up_task_selects() == []
  end

  defp set_ordering(project, milestones, tasks) do
    project |> change(milestones_ordering_state: Enum.map(milestones, &Paths.milestone_id/1)) |> Repo.update!()
    board = Operately.Projects.Project.task_board(project)
    board |> change(tasks_kanban_state: %{"todo" => Enum.map(tasks, &Paths.task_id/1)}) |> Repo.update!()
  end

  defp mark_milestones_deleted(milestones) do
    ids = Enum.map(milestones, & &1.id)

    from(m in "project_milestones", where: type(m.id, :binary_id) in ^ids)
    |> Repo.update_all(set: [deleted_at: DateTime.utc_now()])
  end

  defp migrate_up_task_selects do
    handler_id = {__MODULE__, make_ref()}
    caller = self()

    :ok =
      :telemetry.attach(
        handler_id,
        [:operately, :repo, :query],
        fn _, _, metadata, _ ->
          if self() == caller and metadata.source == "tasks" and String.starts_with?(metadata.query, "SELECT") do
            send(caller, {:task_select, handler_id, metadata.query})
          end
        end,
        nil
      )

    try do
      migrate(:up)
      collect_task_selects(handler_id)
    after
      :telemetry.detach(handler_id)
    end
  end

  defp collect_task_selects(handler_id) do
    receive do
      {:task_select, ^handler_id, query} -> [query | collect_task_selects(handler_id)]
    after
      0 -> []
    end
  end

  defp migrate(direction) do
    module = Operately.Repo.Migrations.RemoveSoftDeletionFromProjectMilestones
    unless Code.ensure_loaded?(module), do: Code.require_file("priv/repo/migrations/20261202163207_remove_soft_deletion_from_project_milestones.exs")
    Ecto.Migration.Runner.run(Repo, Repo.config(), 20_261_202_163_207, module, :forward, direction, direction, log: false)
  end
end
