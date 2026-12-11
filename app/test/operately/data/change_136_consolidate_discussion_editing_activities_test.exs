defmodule Operately.Data.Change136ConsolidateDiscussionEditingActivitiesTest do
  use Operately.DataCase, async: true

  alias Operately.Activities.Activity
  alias Operately.Data.Change136ConsolidateDiscussionEditingActivities, as: Change
  alias Operately.Notifications.Notification

  test "renames goal discussion edits in place, including edits without a surviving discussion", ctx do
    ctx = ctx |> Factory.setup() |> Factory.add_space(:space) |> Factory.add_goal(:goal, :space) |> Factory.add_goal_discussion(:discussion, :goal)
    goal = Repo.preload(ctx.goal, :access_context)

    content = %{
      "company_id" => ctx.company.id,
      "space_id" => ctx.space.id,
      "goal_id" => goal.id,
      "title" => "Edited discussion",
      "edit_notification_recipient_ids" => [ctx.creator.id]
    }

    edit = insert_activity(ctx, goal, "goal_discussion_editing", Map.put(content, "discussion_id", ctx.discussion.id))
    orphan = insert_activity(ctx, goal, "goal_discussion_editing", Map.put(content, "activity_id", Ecto.UUID.generate()))
    current_edit = insert_activity(ctx, goal, "discussion_editing", edit.content)
    notification = Repo.insert!(%Notification{activity_id: edit.id, person_id: ctx.creator.id, read: true})
    notification_count = Repo.aggregate(Notification, :count)

    assert :ok = Change.run()
    assert :ok = Change.run()

    assert Repo.reload!(edit) == %{edit | action: "discussion_editing"}
    assert Repo.reload!(orphan) == %{orphan | action: "discussion_editing"}
    assert Repo.reload!(current_edit) == current_edit
    assert Repo.reload!(notification) == notification
    assert Repo.aggregate(Notification, :count) == notification_count
  end

  defp insert_activity(ctx, goal, action, content) do
    Repo.insert!(%Activity{
      action: action,
      author_id: ctx.creator.id,
      access_context_id: goal.access_context.id,
      content: content
    })
  end
end
