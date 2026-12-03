defmodule Operately.Data.Change129PurgeDeletedSpacesTest do
  use Operately.DataCase

  alias Operately.{ActivitiesFixtures, CommentsFixtures, KpisFixtures, NotificationsFixtures}
  alias Operately.Notifications.SubscriptionList
  alias Operately.Search.{Entry, SourceIndexer}
  alias Operately.Support.DataMigrations.LegacySpace

  test "purges the space and its owned work, preserving work linked from another space", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:removed)
      |> Factory.add_space(:kept)
      |> Factory.add_goal(:goal, :removed)
      |> Factory.add_goal(:subgoal, :kept, parent_goal: :goal)
      |> Factory.add_project(:project, :removed, goal: :goal)
      |> Factory.add_project(:linked_project, :kept, goal: :goal)
      |> Factory.add_project_milestone(:milestone, :project)
      |> Factory.add_project_task(:project_task, :milestone)
      |> Factory.add_goal_discussion(:discussion, :goal)
      |> Factory.add_messages_board(:board, :removed)
      |> Factory.add_message(:message, :board)
      |> Factory.create_space_task(:space_task, :removed)
      |> Factory.fetch_default_resource_hub(:hub, :removed)
      |> Factory.add_document(:document, :hub)

    comment = CommentsFixtures.comment_fixture(ctx.creator, %{entity_type: :message, entity_id: ctx.message.id})
    document_comment = CommentsFixtures.comment_fixture(ctx.creator, %{entity_type: :resource_hub_document, entity_id: ctx.document.id})
    %{reaction: reaction} = ctx |> Map.put(:comment, comment) |> Factory.add_reactions(:reaction, :comment)
    kpi = KpisFixtures.kpi_fixture(ctx.creator, %{space_id: ctx.removed.id})
    entry = KpisFixtures.kpi_entry_fixture(ctx.creator, kpi)
    kpi_comment = CommentsFixtures.comment_fixture(ctx.creator, %{entity_type: :kpi_entry, entity_id: entry.id})

    lists = for owner <- [ctx.message, ctx.document, ctx.space_task, ctx.project_task, ctx.discussion, kpi], do: Repo.get!(SubscriptionList, owner.subscription_list_id)

    assert {:ok, _} = SourceIndexer.sync("project", ctx.linked_project.id)
    linked_entry = Repo.get_by!(Entry, source_type: :project, source_id: ctx.linked_project.id)
    assert linked_entry.goal_id == ctx.goal.id
    assert {:ok, _} = SourceIndexer.sync("task", ctx.space_task.id)
    task_entry = Repo.get_by!(Entry, source_type: :task, source_id: ctx.space_task.id)
    Repo.soft_delete!(ctx.message)

    LegacySpace.restore_deletion_column()
    LegacySpace.mark_deleted!(ctx.removed)
    LegacySpace.migrate(:up)

    removed = [ctx.removed, ctx.goal, ctx.project, ctx.milestone, ctx.project_task, ctx.space_task, ctx.discussion, ctx.message, comment, reaction, ctx.document, document_comment]
    for record <- removed ++ [kpi, entry, kpi_comment, task_entry] ++ lists, do: refute(Repo.reload(record, with_deleted: true))

    assert Repo.reload!(ctx.subgoal).parent_goal_id == nil
    assert Repo.reload!(ctx.linked_project).goal_id == nil
    assert Repo.reload!(linked_entry).goal_id == nil
    assert Repo.reload!(ctx.kept)
  end

  test "cleans up move activities that reference the deleted space from a surviving project or goal", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:removed)
      |> Factory.add_space(:kept)
      |> Factory.add_project(:project, :kept)
      |> Factory.add_goal(:goal, :kept)

    project_context = Operately.Access.get_context!(project_id: ctx.project.id)
    goal_context = Operately.Access.get_context!(goal_id: ctx.goal.id)

    project_move =
      ActivitiesFixtures.activity_fixture(
        action: "project_moved",
        author_id: ctx.creator.id,
        access_context_id: project_context.id,
        content: %{project_id: ctx.project.id, old_space_id: ctx.removed.id, new_space_id: ctx.kept.id}
      )

    goal_move =
      ActivitiesFixtures.activity_fixture(
        action: "goal_space_updating",
        author_id: ctx.creator.id,
        access_context_id: goal_context.id,
        content: %{goal_id: ctx.goal.id, old_space_id: ctx.removed.id, space_id: ctx.kept.id}
      )

    notification = NotificationsFixtures.notification_fixture(activity_id: project_move.id, person_id: ctx.creator.id)

    LegacySpace.restore_deletion_column()
    LegacySpace.mark_deleted!(ctx.removed)
    LegacySpace.migrate(:up)

    for record <- [project_move, goal_move, notification], do: refute(Repo.reload(record))
    assert Repo.reload!(ctx.project)
    assert Repo.reload!(ctx.goal)
  end
end
