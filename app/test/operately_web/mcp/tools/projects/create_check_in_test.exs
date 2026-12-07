defmodule OperatelyWeb.Mcp.Tools.Projects.CreateCheckInTest do
  use Operately.DataCase, async: true
  use Operately.Support.Notifications

  import Operately.CompaniesFixtures
  import Operately.PeopleFixtures
  import Operately.ProjectsFixtures

  alias Operately.Activities.Activity
  alias Operately.AsyncPublishing.ScheduledPostPublishing
  alias Operately.Notifications.SubscriptionList
  alias Operately.People
  alias Operately.Projects.CheckIn
  alias Operately.RichContent
  alias Operately.Support.Factory
  alias OperatelyWeb.Mcp.ToolConnHelper
  alias OperatelyWeb.Mcp.Tools.Projects.CreateCheckIn, as: CreateProjectCheckIn
  alias OperatelyWeb.Paths

  @valid_statuses ["on_track", "caution", "off_track"]

  describe "call/2" do
    test "creates a project check-in for each allowed status with broadcast enabled by default" do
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

    test "subscribes selected people from notify_person_ids" do
      account = account_fixture()
      company = company_fixture(%{company_name: "MCP Company"}, account)
      person = People.get_person(account, company)
      other = person_fixture(%{company_id: company.id})
      project = project_fixture(%{company_id: company.id, creator_id: person.id, group_id: company.company_space_id})

      conn = ToolConnHelper.conn_with_assigns(account, company, person, ["mcp:read", "mcp:write"])

      assert {:ok, %{check_in: check_in}} =
               CreateProjectCheckIn.call(conn, %{
                 "project_id" => Paths.project_id(project),
                 "status" => "on_track",
                 "content" => "Update with recipients",
                 "notify_person_ids" => [Paths.person_id(other)]
               })

      list = subscription_list!(check_in.id)

      refute list.send_to_everyone
      assert Enum.sort(Enum.map(list.subscriptions, & &1.person_id)) == Enum.sort([person.id, other.id])
    end

    test "notifies the project reviewer on publication without notification options" do
      ctx =
        %{}
        |> Factory.setup()
        |> Factory.add_space(:space)
        |> Factory.add_company_member(:reviewer)
        |> Factory.add_company_member(:outsider)
        |> Factory.add_project(:project, :space, reviewer: :reviewer)

      assert {:ok, %{check_in: check_in}} =
               Oban.Testing.with_testing_mode(:manual, fn ->
                 CreateProjectCheckIn.call(ToolConnHelper.conn(ctx), %{
                   "project_id" => Paths.project_id(ctx.project),
                   "status" => "on_track",
                   "content" => "Progress update"
                 })
               end)

      activity = Repo.get_by!(Activity, action: "project_check_in_submitted")
      assert activity.content["check_in_id"] == ToolConnHelper.decode_id!(check_in.id)
      dispatch_activity_notifications(activity.id)
      assert Enum.map(fetch_notifications(activity.id), & &1.person_id) == [ctx.reviewer.id]
    end

    test "uses the saved broadcast choice when a scheduled check-in publishes" do
      ctx =
        %{}
        |> Factory.setup()
        |> Factory.add_space(:space)
        |> Factory.add_company_member(:reviewer)
        |> Factory.add_company_member(:outsider)
        |> Factory.add_project(:project, :space, reviewer: :reviewer)

      scheduled_at = Operately.Time.days_from_now(1) |> DateTime.to_iso8601()

      assert {:ok, %{check_in: check_in}} =
               CreateProjectCheckIn.call(ToolConnHelper.conn(ctx), %{
                 "project_id" => Paths.project_id(ctx.project),
                 "status" => "on_track",
                 "content" => "Scheduled progress update",
                 "scheduled_at" => scheduled_at
               })

      check_in_id = ToolConnHelper.decode_id!(check_in.id)
      assert Repo.get!(CheckIn, check_in_id).state == :scheduled
      assert subscription_list!(check_in.id).send_to_everyone
      refute Repo.get_by(Activity, action: "project_check_in_submitted")

      assert {:ok, %{state: :published}} =
               Oban.Testing.with_testing_mode(:manual, fn ->
                 ScheduledPostPublishing.run("project_check_in", check_in_id)
               end)

      activity = Repo.get_by!(Activity, action: "project_check_in_submitted")
      assert activity.content["check_in_id"] == check_in_id
      dispatch_activity_notifications(activity.id)
      assert Enum.map(fetch_notifications(activity.id), & &1.person_id) == [ctx.reviewer.id]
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

  defp normalize_text(text) do
    text
    |> String.replace(~r/\s+/, " ")
    |> String.trim()
  end
end
