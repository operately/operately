defmodule OperatelyEmail.Emails.DiscussionEditingEmailTest do
  use Operately.DataCase, async: true

  alias Operately.Activities.Activity
  alias Operately.Operations.DiscussionEditing
  alias Operately.People.Person
  alias Operately.Support.RichText
  alias OperatelyEmail.Emails.{DiscussionEditingEmail, GoalDiscussionEditingEmail}
  alias OperatelyWeb.Paths

  test "project edit email and digest refer to the saved edit even after a later change" do
    ctx =
      Factory.setup(%{})
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_contributor(:reader, :project, :as_person)
      |> Factory.add_project_discussion(:discussion, :project)

    body = RichText.rich_text(mentioned_people: [ctx.reader]) |> Jason.decode!()
    assert {:ok, _} = DiscussionEditing.run(ctx.creator, ctx.discussion, %{title: "Release notes", body: body, edit_notification_recipients: []})
    activity = Repo.get_by!(Activity, action: "discussion_editing")
    assert {:ok, current} = DiscussionEditing.run(ctx.creator, ctx.discussion, %{title: "Later title"})

    assert {:ok, _} = DiscussionEditingEmail.send(ctx.reader, activity)
    subject = ~s|(#{ctx.project.name}) #{Person.short_name(ctx.creator)} mentioned you in the discussion "Release notes"|
    assert_received {:email, %{subject: ^subject, text_body: text_body}}
    assert text_body =~ Paths.project_discussion_path(ctx.company, current)

    item = DiscussionEditingEmail.buffered_item(ctx.reader, activity)
    assert item.parent_id == ctx.project.id
    assert item.parent_type == :project
    assert item.headline =~ "Release notes"
  end

  test "goal edit email uses the goal and skips inaccessible discussions" do
    ctx =
      Factory.setup(%{})
      |> Factory.add_space(:space)
      |> Factory.add_space_member(:reader, :space)
      |> Factory.add_company_member(:outsider)
      |> Factory.add_goal(:goal, :space, reviewer: :reader, company_access: Operately.Access.Binding.no_access())
      |> Factory.add_goal_discussion(:discussion, :goal)

    assert {:ok, edited} = DiscussionEditing.run(ctx.creator, ctx.discussion, %{title: "Updated goal discussion", edit_notification_recipients: []})
    activity = Repo.get_by!(Activity, action: "goal_discussion_editing")
    assert {:ok, _} = GoalDiscussionEditingEmail.send(ctx.reader, activity)
    subject = ~s|(#{ctx.goal.name}) #{Person.short_name(ctx.creator)} edited the discussion "Updated goal discussion"|
    assert_received {:email, %{subject: ^subject, text_body: text_body}}
    assert text_body =~ Paths.goal_discussion_path(ctx.company, edited)
    assert :skip = GoalDiscussionEditingEmail.send(ctx.outsider, activity)
  end
end
