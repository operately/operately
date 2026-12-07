defmodule OperatelyWeb.Mcp.Tools.Projects.ResumeTest do
  use Operately.DataCase, async: true
  use Operately.Support.Notifications

  import Ecto.Query, only: [from: 2]

  alias Operately.Activities.Activity
  alias Operately.Notifications.SubscriptionList
  alias Operately.Support.Factory
  alias OperatelyWeb.Mcp.Tools.Projects.Resume
  alias OperatelyWeb.Mcp.ToolConnHelper
  alias OperatelyWeb.Paths

  test "call/2 resumes a paused project with broadcast enabled by default" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_reviewer(:reviewer, :project, :as_person)
      |> Factory.pause_project(:project)

    assert {:ok, %{project: project}} =
             Resume.call(ToolConnHelper.conn(ctx), %{
               "project_id" => Paths.project_id(ctx.project),
               "message" => "Project can resume now"
             })

    assert project.id == Paths.project_id(ctx.project)
    assert ToolConnHelper.reload(ctx.project).status == "active"

    activity = fetch_activity(ctx.project, "project_resuming")
    list = subscription_list!(activity.comment_thread_id)

    assert list.send_to_everyone
    assert Enum.map(list.subscriptions, & &1.person_id) == [ctx.creator.id]
    assert fetch_notifications(activity.id) == []
  end

  test "subscribes selected people from notify_person_ids" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_company_member(:other)
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.pause_project(:project)

    assert {:ok, _} =
             Resume.call(ToolConnHelper.conn(ctx), %{
               "project_id" => Paths.project_id(ctx.project),
               "message" => "Resume with recipients",
               "notify_person_ids" => [Paths.person_id(ctx.other)]
             })

    activity = fetch_activity(ctx.project, "project_resuming")
    list = subscription_list!(activity.comment_thread_id)

    refute list.send_to_everyone
    assert Enum.sort(Enum.map(list.subscriptions, & &1.person_id)) == Enum.sort([ctx.creator.id, ctx.other.id])
    assert Enum.map(fetch_notifications(activity.id), & &1.person_id) == [ctx.other.id]
  end

  test "explicit broadcast also has no automatic recipients" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_reviewer(:reviewer, :project, :as_person)
      |> Factory.pause_project(:project)

    assert {:ok, _} =
             Resume.call(ToolConnHelper.conn(ctx), %{
               "project_id" => Paths.project_id(ctx.project),
               "message" => "Resume for everyone",
               "notify_everyone" => true
             })

    activity = fetch_activity(ctx.project, "project_resuming")
    list = subscription_list!(activity.comment_thread_id)

    assert list.send_to_everyone
    assert fetch_notifications(activity.id) == []
  end

  test "returns invalid_arguments for malformed notify_person_ids" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.pause_project(:project)

    assert {:error, :invalid_arguments} =
             Resume.call(ToolConnHelper.conn(ctx), %{
               "project_id" => Paths.project_id(ctx.project),
               "message" => "Resume",
               "notify_person_ids" => ["definitely-not-a-valid-operately-id-%%%"]
             })
  end

  defp fetch_activity(project, action) do
    from(a in Activity,
      where: a.action == ^action and a.content["project_id"] == ^project.id
    )
    |> Repo.one!()
  end

  defp subscription_list!(parent_id) do
    {:ok, list} = SubscriptionList.get(:system, parent_id: parent_id, opts: [preload: :subscriptions])
    list
  end
end
