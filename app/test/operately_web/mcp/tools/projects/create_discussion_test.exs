defmodule OperatelyWeb.Mcp.Tools.Projects.CreateDiscussionTest do
  use Operately.DataCase, async: true

  alias Operately.Messages.Message
  alias Operately.Notifications.SubscriptionList
  alias Operately.Support.Factory
  alias OperatelyWeb.Mcp.Tools.Projects.CreateDiscussion
  alias OperatelyWeb.Mcp.ToolConnHelper
  alias OperatelyWeb.Paths

  test "call/2 creates a project discussion with broadcast enabled by default" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)

    assert {:ok, %{discussion: discussion}} =
             CreateDiscussion.call(ToolConnHelper.conn(ctx), %{
               "project_id" => Paths.project_id(ctx.project),
               "title" => "Project discussion",
               "content" => "Project discussion content"
             })

    discussion = Operately.Repo.get!(Message, ToolConnHelper.decode_id!(discussion.id))

    assert discussion.state == :published
    assert discussion.title == "Project discussion"
    assert ToolConnHelper.rich_text_to_string(discussion.body) == "Project discussion content"

    list = subscription_list!(discussion.id)

    assert list.send_to_everyone
    assert Enum.map(list.subscriptions, & &1.person_id) == [ctx.creator.id]
  end

  test "creates drafts and scheduled discussions" do
    ctx = %{} |> Factory.setup() |> Factory.add_space(:space) |> Factory.add_project(:project, :space)
    conn = ToolConnHelper.conn(ctx)
    inputs = %{"project_id" => Paths.project_id(ctx.project), "title" => "Planning", "content" => "Agenda"}
    time = Operately.Time.days_from_now(1) |> DateTime.truncate(:second)

    assert {:ok, %{discussion: draft}} = CreateDiscussion.call(conn, Map.put(inputs, "post_as_draft", true))
    assert Operately.Repo.get!(Message, ToolConnHelper.decode_id!(draft.id)).state == :draft

    assert {:ok, %{discussion: scheduled}} = CreateDiscussion.call(conn, Map.put(inputs, "scheduled_at", DateTime.to_iso8601(time)))
    assert %{state: :scheduled, scheduled_at: ^time} = Operately.Repo.get!(Message, ToolConnHelper.decode_id!(scheduled.id))
  end

  test "subscribes selected people from notify_person_ids" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_company_member(:other)
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)

    assert {:ok, %{discussion: discussion}} =
             CreateDiscussion.call(ToolConnHelper.conn(ctx), %{
               "project_id" => Paths.project_id(ctx.project),
               "title" => "Project discussion",
               "content" => "Notify selected people",
               "notify_person_ids" => [Paths.person_id(ctx.other)]
             })

    list = subscription_list!(ToolConnHelper.decode_id!(discussion.id))

    refute list.send_to_everyone
    assert Enum.sort(Enum.map(list.subscriptions, & &1.person_id)) == Enum.sort([ctx.creator.id, ctx.other.id])
  end

  test "sets send_to_everyone when notify_everyone is true" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)

    assert {:ok, %{discussion: discussion}} =
             CreateDiscussion.call(ToolConnHelper.conn(ctx), %{
               "project_id" => Paths.project_id(ctx.project),
               "title" => "Project discussion",
               "content" => "Notify everyone",
               "notify_everyone" => true
             })

    list = subscription_list!(ToolConnHelper.decode_id!(discussion.id))

    assert list.send_to_everyone
  end

  test "returns invalid_arguments for malformed notify_person_ids" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)

    assert {:error, :invalid_arguments} =
             CreateDiscussion.call(ToolConnHelper.conn(ctx), %{
               "project_id" => Paths.project_id(ctx.project),
               "title" => "Project discussion",
               "content" => "Bad recipients",
               "notify_person_ids" => ["definitely-not-a-valid-operately-id-%%%"]
             })
  end

  defp subscription_list!(parent_id) do
    {:ok, list} = SubscriptionList.get(:system, parent_id: parent_id, opts: [preload: :subscriptions])
    list
  end
end
