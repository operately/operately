defmodule Operately.Data.Change126PurgeDeletedProjectMilestonesTest do
  use Operately.DataCase

  alias Operately.Notifications.SubscriptionList
  alias Operately.Search.{Entry, SourceIndexer}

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

    kept_milestone = OperatelyWeb.Paths.milestone_id(ctx.kept)
    kept_task = OperatelyWeb.Paths.task_id(ctx.kept_task)
    project = ctx.project |> change(milestones_ordering_state: [OperatelyWeb.Paths.milestone_id(ctx.removed), kept_milestone]) |> Repo.update!()
    board = Operately.Projects.Project.task_board(project)
    board |> change(tasks_kanban_state: %{"todo" => [kept_task, OperatelyWeb.Paths.task_id(ctx.removed_task)]}) |> Repo.update!()

    migrate(:down)

    from(m in "project_milestones", where: type(m.id, :binary_id) == ^ctx.removed.id)
    |> Repo.update_all(set: [deleted_at: DateTime.utc_now()])

    migrate(:up)

    for record <- [ctx.removed, ctx.removed_task, ctx.comment, ctx.reaction] ++ removed_entries ++ removed_lists, do: refute(Repo.reload(record))

    for owner <- [ctx.kept, ctx.kept_task] do
      assert Repo.reload(owner)
      assert Repo.get_by(Entry, source_id: owner.id)
      assert Repo.get(SubscriptionList, owner.subscription_list_id)
    end

    assert Repo.reload!(project).milestones_ordering_state == [kept_milestone]
    assert Repo.reload!(board).tasks_kanban_state == %{"todo" => [kept_task]}
  end

  defp migrate(direction) do
    module = Operately.Repo.Migrations.RemoveSoftDeletionFromProjectMilestones
    unless Code.ensure_loaded?(module), do: Code.require_file("priv/repo/migrations/20261202163207_remove_soft_deletion_from_project_milestones.exs")
    Ecto.Migration.Runner.run(Repo, Repo.config(), 20_261_202_163_207, module, :forward, direction, direction, log: false)
  end
end
