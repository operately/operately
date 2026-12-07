defmodule OperatelyWeb.Mcp.Tools.Goals.CreateCheckInTest do
  use Operately.DataCase, async: true
  use Operately.Support.Notifications

  import Operately.CompaniesFixtures
  import Operately.GoalsFixtures
  import Operately.PeopleFixtures

  alias Operately.Goals
  alias Operately.Activities.Activity
  alias Operately.Notifications.SubscriptionList
  alias Operately.People
  alias Operately.RichContent
  alias Operately.Support.Factory
  alias OperatelyWeb.Mcp.ToolConnHelper
  alias OperatelyWeb.Mcp.Tools.Goals.CreateCheckIn, as: CreateGoalCheckIn
  alias OperatelyWeb.Paths

  @valid_statuses ["on_track", "caution", "off_track"]

  describe "call/2" do
    test "creates a goal check-in for each allowed status with broadcast enabled by default" do
      account = account_fixture()
      company = company_fixture(%{company_name: "MCP Company"}, account)
      person = People.get_person(account, company)
      goal = goal_fixture(person, %{space_id: company.company_space_id})

      conn = ToolConnHelper.conn_with_assigns(account, company, person, ["mcp:read", "mcp:write"])

      Enum.each(@valid_statuses, fn status ->
        assert {:ok, %{check_in: check_in}} =
                 CreateGoalCheckIn.call(conn, %{
                   "goal_id" => Paths.goal_id(goal),
                   "status" => status,
                   "content" => "# #{status}\n\nUpdate"
                 })

        assert check_in.status == status
        assert check_in.message |> Jason.decode!() |> RichContent.rich_content_to_string() |> normalize_text() == "#{status} Update"

        list = subscription_list!(check_in.id)

        assert list.send_to_everyone
        assert Enum.map(list.subscriptions, & &1.person_id) == [person.id]
      end)

      assert length(Goals.list_updates(goal)) == 3
    end

    test "subscribes selected people from notify_person_ids" do
      account = account_fixture()
      company = company_fixture(%{company_name: "MCP Company"}, account)
      person = People.get_person(account, company)
      other = person_fixture(%{company_id: company.id})
      goal = goal_fixture(person, %{space_id: company.company_space_id})

      conn = ToolConnHelper.conn_with_assigns(account, company, person, ["mcp:read", "mcp:write"])

      assert {:ok, %{check_in: check_in}} =
               CreateGoalCheckIn.call(conn, %{
                 "goal_id" => Paths.goal_id(goal),
                 "status" => "on_track",
                 "content" => "Update with recipients",
                 "notify_person_ids" => [Paths.person_id(other)]
               })

      list = subscription_list!(check_in.id)

      refute list.send_to_everyone
      assert Enum.sort(Enum.map(list.subscriptions, & &1.person_id)) == Enum.sort([person.id, other.id])
    end

    test "notifies the goal reviewer on publication without notification options" do
      ctx =
        %{}
        |> Factory.setup()
        |> Factory.add_space(:space)
        |> Factory.add_space_member(:reviewer, :space)
        |> Factory.add_company_member(:outsider)
        |> Factory.add_goal(:goal, :space, reviewer: :reviewer)

      assert {:ok, %{check_in: check_in}} =
               Oban.Testing.with_testing_mode(:manual, fn ->
                 CreateGoalCheckIn.call(ToolConnHelper.conn(ctx), %{
                   "goal_id" => Paths.goal_id(ctx.goal),
                   "status" => "on_track",
                   "content" => "Progress update"
                 })
               end)

      activity = Repo.get_by!(Activity, action: "goal_check_in")
      assert activity.content["update_id"] == ToolConnHelper.decode_id!(check_in.id)
      dispatch_activity_notifications(activity.id)
      assert Enum.map(fetch_notifications(activity.id), & &1.person_id) == [ctx.reviewer.id]
    end

    test "returns invalid_arguments for malformed identifiers and blank content" do
      account = account_fixture()
      company = company_fixture(%{company_name: "MCP Company"}, account)
      person = People.get_person(account, company)

      conn = ToolConnHelper.conn_with_assigns(account, company, person, ["mcp:read", "mcp:write"])

      assert {:error, :invalid_arguments} =
               CreateGoalCheckIn.call(conn, %{
                 "goal_id" => "definitely-not-a-valid-operately-id-%%%",
                 "status" => "on_track",
                 "content" => "Update"
               })

      goal = goal_fixture(person, %{space_id: company.company_space_id})

      assert {:error, :invalid_arguments} =
               CreateGoalCheckIn.call(conn, %{
                 "goal_id" => Paths.goal_id(goal),
                 "status" => "on_track",
                 "content" => "   "
               })

      assert {:error, :invalid_arguments} =
               CreateGoalCheckIn.call(conn, %{
                 "goal_id" => Paths.goal_id(goal),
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
