defmodule Operately.Data.Change139RepairProjectSearchGoalIdsTest do
  use Operately.DataCase, async: true

  alias Operately.Data.Change139RepairProjectSearchGoalIds, as: Change
  alias Operately.Search
  alias Operately.Search.SourceIndexer

  test "restores search after adding or clearing a parent goal without changing project documents", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_goal(:goal, :space)
      |> Factory.add_project(:project, :space, name: "Notion rollout")
      |> Factory.add_project_milestone(:milestone, :project)
      |> Factory.add_project_task(:task, :milestone, name: "Review Notion access")
      |> Factory.add_project(:detached, :space, name: "Notion archive", goal: :goal)
      |> Factory.add_resource_hub(:hub, :project, :creator)
      |> Factory.add_document(:doc, :hub, name: "Notion handbook")

    assert {:ok, _} = SourceIndexer.sync("task", ctx.task.id)
    assert {:ok, _} = SourceIndexer.sync("resource_hub_document", ctx.doc.id)

    # Simulate parent goal changes made before the mutation refreshed the index.
    ctx.project |> Ecto.Changeset.change(goal_id: ctx.goal.id) |> Repo.update!()
    ctx.detached |> Ecto.Changeset.change(goal_id: nil) |> Repo.update!()
    assert [%{id: id}] = Search.search_company(ctx.creator, "notion")
    assert id == ctx.doc.id

    assert :ok = Change.run()
    assert :ok = Change.run()

    results = Search.search_company(ctx.creator, "notion")
    assert MapSet.new(results, & &1.id) == MapSet.new([ctx.project.id, ctx.task.id, ctx.detached.id, ctx.doc.id])
  end
end
