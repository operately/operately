defmodule OperatelyWeb.Mcp.Tools.Projects.CreateCheckInTest do
  use Operately.DataCase, async: true
  use Operately.Support.Notifications
  use Oban.Testing, repo: Operately.Repo

  import Ecto.Query, only: [from: 2]

  import Operately.CompaniesFixtures
  import Operately.PeopleFixtures
  import Operately.ProjectsFixtures

  alias Operately.Access
  alias Operately.Access.Binding
  alias Operately.Activities.Activity
  alias Operately.Notifications.BufferedEmailWorker
  alias Operately.Notifications.SubscriptionList
  alias Operately.People
  alias Operately.Projects.CheckIn
  alias Operately.Projects.Notifications, as: ProjectNotifications
  alias Operately.RichContent
  alias Operately.Support.Factory
  alias OperatelyWeb.Mcp.ToolConnHelper
  alias OperatelyWeb.Mcp.Tools.Projects.CreateCheckIn, as: CreateProjectCheckIn
  alias OperatelyWeb.Paths

  @valid_statuses ["on_track", "caution", "off_track"]

  describe "call/2" do
    test "creates a project check-in for each allowed status with safe defaults" do
      account = account_fixture()
      company = company_fixture(%{company_name: "MCP Company"}, account)
      person = People.get_person(account, company)
      project = project_fixture(%{company_id: company.id, creator_id: person.id, group_id: company.company_space_id})

      conn = ToolConnHelper.conn_with_assigns(account, company, person, ["mcp:read", "mcp:write"])

      Enum.each(@valid_statuses, fn status ->
        assert {:ok, %{check_in: check_in}} =
                 CreateProjectCheckIn.call(conn, %{
                   "project_id" => Paths.project_id(project),
                   "status" => status,
                   "content" => "**#{status}** update"
                 })

        assert check_in.status == status
        assert check_in.description |> Jason.decode!() |> RichContent.rich_content_to_string() |> normalize_text() == "#{status} update"

        list = subscription_list!(check_in.id)

        assert list.send_to_everyone
        assert Enum.map(list.subscriptions, & &1.person_id) == [person.id]
      end)

      assert Repo.aggregate(CheckIn, :count) == 3
    end

    test "subscribes and notifies eligible reviewers and contributors when notification options are omitted" do
      ctx =
        %{}
        |> Factory.setup()
        |> Factory.add_space(:space)
        |> Factory.add_project(:project, :space, champion: :creator, company_access_level: Binding.no_access(), space_access_level: Binding.no_access())
        |> Factory.add_project_reviewer(:reviewer, :project, :as_person)
        |> Factory.add_project_contributor(:contributor, :project, :as_person)
        |> Factory.add_project_contributor(:no_access, :project, :as_person)
        |> Factory.add_project_contributor(:suspended, :project, :as_person)
        |> Factory.add_company_member(:unrelated)

      context = Access.get_context!(project_id: ctx.project.id)
      Access.unbind_person(context, ctx.no_access.id)
      {:ok, _} = People.update_person(ctx.suspended, %{suspended: true, suspended_at: DateTime.utc_now()})

      conn = ToolConnHelper.conn_with_assigns(ctx.account, ctx.company, ctx.creator, ["mcp:read", "mcp:write"])

      {:ok, %{check_in: check_in}} =
        Oban.Testing.with_testing_mode(:manual, fn ->
          CreateProjectCheckIn.call(conn, %{
            "project_id" => Paths.project_id(ctx.project),
            "status" => "on_track",
            "content" => "Milestone complete"
          })
        end)

      activity = submitted_activity!(check_in.id)
      list = subscription_list!(check_in.id)
      assert list.send_to_everyone
      assert Enum.sort(Enum.map(list.subscriptions, & &1.person_id)) == Enum.sort([ctx.creator.id, ctx.reviewer.id, ctx.contributor.id])

      assert Enum.sort(ProjectNotifications.get_check_in_subscribers(ToolConnHelper.decode_id!(check_in.id))) ==
               Enum.sort([ctx.creator.id, ctx.reviewer.id, ctx.contributor.id])

      assert notifications_count(action: "project_check_in_submitted") == 0

      Oban.Testing.with_testing_mode(:manual, fn ->
        dispatch_activity_notifications(activity.id)

        notifications = fetch_notifications(activity.id, action: "project_check_in_submitted")
        assert Enum.sort(Enum.map(notifications, & &1.person_id)) == Enum.sort([ctx.reviewer.id, ctx.contributor.id])
        assert Enum.all?(notifications, & &1.should_send_email)
        assert Enum.all?(notifications, & &1.email_batch_id)

        for notification <- notifications do
          assert_enqueued(worker: BufferedEmailWorker, args: %{email_batch_id: notification.email_batch_id})
        end
      end)
    end

    test "drafts and scheduled check-ins do not notify contributors before publication" do
      ctx =
        %{}
        |> Factory.setup()
        |> Factory.add_space(:space)
        |> Factory.add_project(:project, :space, champion: :creator)
        |> Factory.add_project_reviewer(:reviewer, :project, :as_person)

      conn = ToolConnHelper.conn_with_assigns(ctx.account, ctx.company, ctx.creator, ["mcp:read", "mcp:write"])
      scheduled_at = DateTime.utc_now() |> DateTime.add(2, :day) |> DateTime.truncate(:second) |> DateTime.to_iso8601()

      for publishing_inputs <- [%{"post_as_draft" => true}, %{"scheduled_at" => scheduled_at}] do
        inputs =
          Map.merge(
            %{
              "project_id" => Paths.project_id(ctx.project),
              "status" => "on_track",
              "content" => "Not published yet"
            },
            publishing_inputs
          )

        {:ok, %{check_in: check_in}} = Oban.Testing.with_testing_mode(:manual, fn -> CreateProjectCheckIn.call(conn, inputs) end)
        list = subscription_list!(check_in.id)
        assert list.send_to_everyone
        assert Enum.sort(Enum.map(list.subscriptions, & &1.person_id)) == Enum.sort([ctx.creator.id, ctx.reviewer.id])
        refute submitted_activity?(check_in.id)
      end

      assert notifications_count(action: "project_check_in_submitted") == 0
    end

    test "notifies only selected people from notify_person_ids" do
      ctx =
        %{}
        |> Factory.setup()
        |> Factory.add_space(:space)
        |> Factory.add_project(:project, :space, champion: :creator)
        |> Factory.add_project_reviewer(:reviewer, :project, :as_person)
        |> Factory.add_project_contributor(:contributor, :project, :as_person)

      conn = ToolConnHelper.conn_with_assigns(ctx.account, ctx.company, ctx.creator, ["mcp:read", "mcp:write"])

      assert {:ok, %{check_in: check_in}} =
               Oban.Testing.with_testing_mode(:manual, fn ->
                 CreateProjectCheckIn.call(conn, %{
                   "project_id" => Paths.project_id(ctx.project),
                   "status" => "on_track",
                   "content" => "Update with recipients",
                   "notify_person_ids" => [Paths.person_id(ctx.reviewer)]
                 })
               end)

      list = subscription_list!(check_in.id)

      refute list.send_to_everyone
      assert Enum.sort(Enum.map(list.subscriptions, & &1.person_id)) == Enum.sort([ctx.creator.id, ctx.reviewer.id])

      activity = submitted_activity!(check_in.id)
      dispatch_activity_notifications(activity.id)
      assert Enum.map(fetch_notifications(activity.id, action: "project_check_in_submitted"), & &1.person_id) == [ctx.reviewer.id]
    end

    test "explicit false and an empty recipient list each opt out of contributor notifications" do
      ctx =
        %{}
        |> Factory.setup()
        |> Factory.add_space(:space)
        |> Factory.add_project(:project, :space, champion: :creator)
        |> Factory.add_project_reviewer(:reviewer, :project, :as_person)

      conn = ToolConnHelper.conn_with_assigns(ctx.account, ctx.company, ctx.creator, ["mcp:read", "mcp:write"])

      for notification_inputs <- [%{"notify_everyone" => false}, %{"notify_person_ids" => []}] do
        inputs =
          Map.merge(
            %{
              "project_id" => Paths.project_id(ctx.project),
              "status" => "on_track",
              "content" => "No automatic notifications"
            },
            notification_inputs
          )

        {:ok, %{check_in: check_in}} = Oban.Testing.with_testing_mode(:manual, fn -> CreateProjectCheckIn.call(conn, inputs) end)
        list = subscription_list!(check_in.id)
        refute list.send_to_everyone
        assert Enum.map(list.subscriptions, & &1.person_id) == [ctx.creator.id]

        activity = submitted_activity!(check_in.id)
        dispatch_activity_notifications(activity.id)
        assert fetch_notifications(activity.id, action: "project_check_in_submitted") == []
      end
    end

    test "sets send_to_everyone when notify_everyone is true" do
      account = account_fixture()
      company = company_fixture(%{company_name: "MCP Company"}, account)
      person = People.get_person(account, company)
      project = project_fixture(%{company_id: company.id, creator_id: person.id, group_id: company.company_space_id})

      conn = ToolConnHelper.conn_with_assigns(account, company, person, ["mcp:read", "mcp:write"])

      assert {:ok, %{check_in: check_in}} =
               CreateProjectCheckIn.call(conn, %{
                 "project_id" => Paths.project_id(project),
                 "status" => "on_track",
                 "content" => "Broadcast update",
                 "notify_everyone" => true
               })

      list = subscription_list!(check_in.id)

      assert list.send_to_everyone
    end

    test "returns invalid_arguments for malformed identifiers and blank content" do
      account = account_fixture()
      company = company_fixture(%{company_name: "MCP Company"}, account)
      person = People.get_person(account, company)

      conn = ToolConnHelper.conn_with_assigns(account, company, person, ["mcp:read", "mcp:write"])

      assert {:error, :invalid_arguments} =
               CreateProjectCheckIn.call(conn, %{
                 "project_id" => "definitely-not-a-valid-operately-id-%%%",
                 "status" => "on_track",
                 "content" => "Update"
               })

      project = project_fixture(%{company_id: company.id, creator_id: person.id, group_id: company.company_space_id})

      assert {:error, :invalid_arguments} =
               CreateProjectCheckIn.call(conn, %{
                 "project_id" => Paths.project_id(project),
                 "status" => "on_track",
                 "content" => "   "
               })

      assert {:error, :invalid_arguments} =
               CreateProjectCheckIn.call(conn, %{
                 "project_id" => Paths.project_id(project),
                 "status" => "on_track",
                 "content" => "Update",
                 "notify_person_ids" => ["definitely-not-a-valid-operately-id-%%%"]
               })
    end
  end

  defp subscription_list!(encoded_id) do
    id = ToolConnHelper.decode_id!(encoded_id)
    {:ok, list} = SubscriptionList.get(:system, parent_id: id, opts: [preload: :subscriptions])
    list
  end

  defp submitted_activity!(encoded_check_in_id) do
    Repo.one!(submitted_activity_query(encoded_check_in_id))
  end

  defp submitted_activity?(encoded_check_in_id) do
    Repo.exists?(submitted_activity_query(encoded_check_in_id))
  end

  defp submitted_activity_query(encoded_check_in_id) do
    check_in_id = ToolConnHelper.decode_id!(encoded_check_in_id)

    from(a in Activity, where: a.action == "project_check_in_submitted" and a.content["check_in_id"] == ^check_in_id)
  end

  defp normalize_text(text) do
    text
    |> String.replace(~r/\s+/, " ")
    |> String.trim()
  end
end
