defmodule Operately.Data.Change127PurgeDeletedProjectsTest do
  use Operately.DataCase

  alias Operately.Notifications.SubscriptionList
  alias Operately.Search.{Entry, SourceIndexer}
  alias Operately.Support.DataMigrations.LegacyProject
  alias Operately.Support.RichText

  test "purges a marked project and its children, preserving the goal, space and sibling project", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_goal(:goal, :space)
      |> Factory.add_project(:removed, :space, goal: :goal)
      |> Factory.add_project(:kept, :space, goal: :goal)
      |> Factory.add_project_milestone(:milestone, :removed)
      |> Factory.add_project_task(:task, :milestone)
      |> Factory.add_project_discussion(:discussion, :removed)
      |> Factory.add_comment(:comment, :discussion)
      |> Factory.add_reactions(:reaction, :comment)
      |> Factory.add_project_discussion(:kept_discussion, :kept)
      |> Factory.fetch_default_project_resource_hub(:hub, :removed)
      |> Factory.add_document(:document, :hub, content: RichText.rich_text("Project notes"))
      |> Factory.add_inline_thread(:thread, :document, from: 1, to: 8, quote: "Project")

    [inline_comment] = ctx.thread.messages

    assert {:ok, _} = SourceIndexer.sync_all("project", [ctx.removed.id, ctx.kept.id])
    removed_entry = Repo.get_by!(Entry, source_id: ctx.removed.id)
    kept_entry = Repo.get_by!(Entry, source_id: ctx.kept.id)
    lists = for owner <- [ctx.removed, ctx.milestone, ctx.task, ctx.discussion, ctx.document], do: Repo.get!(SubscriptionList, owner.subscription_list_id)

    LegacyProject.restore_deletion_column()
    LegacyProject.mark_deleted!(ctx.removed)
    LegacyProject.migrate(:up)

    for record <- [ctx.removed, ctx.milestone, ctx.task, ctx.discussion, ctx.comment, ctx.reaction, ctx.thread, inline_comment, removed_entry] ++ lists do
      refute Repo.reload(record)
    end

    for record <- [ctx.space, ctx.goal, ctx.kept, ctx.kept_discussion, kept_entry], do: assert(Repo.reload(record))
    assert Repo.reload!(ctx.kept).goal_id == ctx.goal.id
  end

  test "purges a moved task's original space comments and subscriptions", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.create_space_task(:task, :space)

    comment = Operately.CommentsFixtures.comment_fixture(ctx.creator, %{entity_type: :space_task, entity_id: ctx.task.id})
    ctx = ctx |> Map.put(:comment, comment) |> Factory.add_reactions(:reaction, :comment)

    list = Repo.get!(SubscriptionList, ctx.task.subscription_list_id)
    assert list.parent_type == :space_task
    assert {:ok, _} = Operately.Operations.TaskMoving.run(ctx.creator, ctx.task, :project, ctx.project)

    LegacyProject.restore_deletion_column()
    LegacyProject.mark_deleted!(ctx.project)
    LegacyProject.migrate(:up)

    for record <- [ctx.task, ctx.comment, ctx.reaction, list], do: refute(Repo.reload(record))
    assert Repo.reload(ctx.space)
  end
end
