defmodule OperatelyWeb.Mcp.Tools.Projects.UpdateDiscussionTest do
  use Operately.DataCase, async: true
  use Operately.Support.Notifications

  alias Operately.Support.Factory
  alias OperatelyWeb.Mcp.Tools.Projects.UpdateDiscussion
  alias OperatelyWeb.Mcp.ToolConnHelper
  alias OperatelyWeb.Paths

  test "changes the schedule without resending content" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_discussion(:draft, :project, post_as_draft: true)

    conn = ToolConnHelper.conn(ctx)
    inputs = %{"discussion_id" => Paths.message_id(ctx.draft)}

    for days <- [1, 2] do
      time = Operately.Time.days_from_now(days) |> DateTime.truncate(:second)
      assert {:ok, _} = UpdateDiscussion.call(conn, Map.put(inputs, "scheduled_at", DateTime.to_iso8601(time)))
      assert %{state: :scheduled, scheduled_at: ^time} = scheduled = ToolConnHelper.reload(ctx.draft)
      assert scheduled.title == ctx.draft.title
      assert scheduled.body == ctx.draft.body
    end

    assert {:ok, _} = UpdateDiscussion.call(conn, Map.put(inputs, "state", "draft"))
    assert %{state: :draft, scheduled_at: nil} = ToolConnHelper.reload(ctx.draft)
  end

  test "call/2 updates a project discussion" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_discussion(:discussion, :project)

    assert {:ok, %{discussion: discussion}} =
             UpdateDiscussion.call(ToolConnHelper.conn(ctx), %{
               "discussion_id" => Paths.message_id(ctx.discussion),
               "title" => "Updated project discussion",
               "content" => "Updated project discussion content"
             })

    assert discussion.title == "Updated project discussion"

    discussion = ToolConnHelper.reload(ctx.discussion)

    assert discussion.title == "Updated project discussion"
    assert ToolConnHelper.rich_text_to_string(discussion.body) == "Updated project discussion content"
  end

  test "notify_person_ids limits a published edit to selected subscribers" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_contributor(:selected, :project, :as_person)
      |> Factory.add_project_contributor(:other, :project, :as_person)
      |> Factory.add_project_discussion(:discussion, :project)

    assert {:ok, %{discussion: discussion}} =
             UpdateDiscussion.call(ToolConnHelper.conn(ctx), %{
               "discussion_id" => Paths.message_id(ctx.discussion),
               "title" => "Updated with recipients",
               "content" => "Updated body",
               "notify_person_ids" => [Paths.person_id(ctx.selected)],
               "notify_everyone" => false
             })

    assert discussion.title == "Updated with recipients"
    activity = Repo.get_by!(Operately.Activities.Activity, action: "discussion_editing")
    assert Enum.map(fetch_notifications(activity.id), & &1.person_id) == [ctx.selected.id]
  end

  test "returns invalid_arguments for malformed notify_person_ids" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_discussion(:discussion, :project)

    assert {:error, :invalid_arguments} =
             UpdateDiscussion.call(ToolConnHelper.conn(ctx), %{
               "discussion_id" => Paths.message_id(ctx.discussion),
               "title" => "Updated",
               "content" => "Updated body",
               "notify_person_ids" => ["definitely-not-a-valid-operately-id-%%%"]
             })
  end
end
