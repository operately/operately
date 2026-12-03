defmodule Operately.Data.Change128PurgeDeletedGoalsTest do
  use Operately.DataCase

  alias Operately.Notifications.SubscriptionList
  alias Operately.Search.{Entry, SourceIndexer}
  alias Operately.Support.DataMigrations.LegacyGoal
  alias Operately.Support.RichText

  test "purges a marked goal and its children while keeping linked work in every space", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_space(:other_space)
      |> Factory.add_goal(:goal, :space)
      |> Factory.add_goal(:subgoal, :other_space, parent_goal: :goal)
      |> Factory.add_project(:project, :space, goal: :goal)
      |> Factory.add_project(:other_project, :other_space, goal: :goal)
      |> Factory.add_goal_check(:check, :goal)
      |> Factory.add_goal_update(:update, :goal, :creator)
      |> Factory.add_goal_discussion(:discussion, :goal)
      |> Factory.add_comment(:comment, :discussion)
      |> Factory.add_reactions(:reaction, :comment)
      |> Factory.fetch_default_goal_resource_hub(:hub, :goal)
      |> Factory.add_document(:document, :hub, content: RichText.rich_text("Goal notes"))
      |> Factory.add_inline_thread(:thread, :document, from: 1, to: 5, quote: "Goal")

    kpi = Operately.KpisFixtures.kpi_fixture(ctx.creator, %{space_id: ctx.other_space.id})
    kpi |> change(goal_id: ctx.goal.id) |> Repo.update!()
    [inline_comment] = ctx.thread.messages
    lists = for owner <- [ctx.update, ctx.discussion, ctx.document], do: Repo.get!(SubscriptionList, owner.subscription_list_id)
    assert {:ok, _} = SourceIndexer.sync("project", ctx.other_project.id)
    assert {:ok, _} = SourceIndexer.sync("goal", ctx.goal.id)
    project_entry = Repo.get_by!(Entry, source_type: :project, source_id: ctx.other_project.id)
    assert project_entry.goal_id == ctx.goal.id
    goal_entry = Repo.get_by!(Entry, source_type: :goal, source_id: ctx.goal.id)

    space_context = Operately.Access.get_context!(group_id: ctx.space.id)
    activity = Operately.ActivitiesFixtures.activity_fixture(action: "goal_archived", author_id: ctx.creator.id, access_context_id: space_context.id, content: %{goal_id: ctx.goal.id})
    notification = Operately.NotificationsFixtures.notification_fixture(activity_id: activity.id, person_id: ctx.creator.id)

    LegacyGoal.restore_deletion_column()
    LegacyGoal.mark_deleted!(ctx.goal)
    LegacyGoal.migrate(:up)

    for record <- [ctx.goal, ctx.check, ctx.update, ctx.discussion, ctx.comment, ctx.reaction, ctx.hub, ctx.document, ctx.thread, inline_comment, goal_entry, activity, notification] ++ lists do
      refute Repo.reload(record)
    end

    assert Repo.reload!(ctx.subgoal).parent_goal_id == nil
    for record <- [ctx.project, ctx.other_project, project_entry, kpi], do: assert(is_nil(Repo.reload!(record).goal_id))
  end
end
