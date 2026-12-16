defmodule Operately.Operations.GoalCreationTest do
  use Operately.DataCase
  use Operately.Support.Notifications

  import Operately.CompaniesFixtures
  import Operately.PeopleFixtures
  import Operately.GroupsFixtures
  alias Operately.Support.RichText

  alias Operately.Access
  alias Operately.Access.Binding
  alias Operately.Goals
  alias Operately.Activities.Activity
  alias Operately.ResourceHubs

  @target_attrs %{ name: "First response time", from: 30, to: 15, unit: "minutes", index: 0 }

  setup do
    company = company_fixture()
    creator = person_fixture_with_account(%{company_id: company.id})
    champion = person_fixture_with_account(%{company_id: company.id})
    reviewer = person_fixture_with_account(%{company_id: company.id})
    space = group_fixture(creator)

    attrs = %{
      space_id: space.id,
      name: "some name",
      champion_id: champion.id,
      reviewer_id: reviewer.id,
      timeframe: %{ type: "days", start_date: Date.utc_today(), end_date: Date.add(Date.utc_today(), 2) },
      targets: [ @target_attrs ],
      company_access_level: Binding.comment_access(),
      space_access_level: Binding.edit_access(),
      anonymous_access_level: Binding.view_access(),
    }

    {:ok, attrs: attrs, company: company, space: space, creator: creator, reviewer: reviewer, champion: champion}
  end

  test "goal creation activates the workspace and a rollback removes activation", ctx do
    previous = Application.get_env(:operately, :conversion_analytics)
    Application.put_env(:operately, :conversion_analytics, enabled: true, token: "test")

    on_exit(fn -> Application.put_env(:operately, :conversion_analytics, previous) end)

    Oban.Testing.with_testing_mode(:manual, fn ->
      account = Repo.get!(Operately.People.Account, ctx.creator.account_id)
      Repo.transaction(fn -> Operately.Analytics.workspace_created(ctx.company, account, %{}) end)
      Repo.transaction(fn ->
        assert {:ok, _} = Operately.Operations.GoalCreation.run(ctx.creator, ctx.attrs, %{channel: "api"})
        assert Repo.aggregate(Operately.Analytics.Activation, :count) == 1
        Repo.rollback(:cancelled)
      end)
      assert Repo.all(Operately.Analytics.Activation) == []
      assert {:ok, _} = Operately.Operations.GoalCreation.run(ctx.creator, ctx.attrs, %{channel: "api"})
      assert Repo.aggregate(Operately.Analytics.Activation, :count) == 1
    end)
  end

  test "GoalCreation operation creates goal and context", ctx do
    assert Goals.list_goals() == []

    {:ok, goal} = Operately.Operations.GoalCreation.run(ctx.creator, ctx.attrs)

    assert Goals.list_goals() == [goal]
    assert Access.get_context(goal_id: goal.id)
  end

  test "GoalCreation operation completes company setup", ctx do
    refute ctx.company.setup_completed

    {:ok, _goal} = Operately.Operations.GoalCreation.run(ctx.creator, ctx.attrs)

    assert Operately.Repo.reload(ctx.company).setup_completed
  end

  test "GoalCreation operation creates a default goal-backed resource hub", ctx do
    {:ok, goal} = Operately.Operations.GoalCreation.run(ctx.creator, ctx.attrs)
    goal_id = goal.id

    assert [%{goal_id: ^goal_id, project_id: nil, space_id: nil, name: "Documents & Files"}] =
             ResourceHubs.list_resource_hubs(goal)
  end

  test "GoalCreation operation creates targets", ctx do
    {:ok, goal} = Operately.Operations.GoalCreation.run(ctx.creator, ctx.attrs)

    targets = Goals.list_targets(goal.id)

    assert length(targets) == 1

    target = hd(targets)

    assert target.name == @target_attrs[:name]
    assert target.from == @target_attrs[:from]
    assert target.to == @target_attrs[:to]
    assert target.unit == @target_attrs[:unit]
    assert target.index == @target_attrs[:index]
  end

  test "GoalCreation operation creates bindings to company", ctx do
    {:ok, goal} = Operately.Operations.GoalCreation.run(ctx.creator, ctx.attrs)

    context = Access.get_context!(goal_id: goal.id)
    full_access = Access.get_group!(company_id: ctx.company.id, tag: :full_access)
    standard = Access.get_group!(company_id: ctx.company.id, tag: :standard)
    anonymous = Access.get_group!(company_id: ctx.company.id, tag: :anonymous)

    assert Access.get_binding(context_id: context.id, group_id: full_access.id, access_level: Binding.full_access())
    assert Access.get_binding(context_id: context.id, group_id: standard.id, access_level: Binding.comment_access())
    assert Access.get_binding(context_id: context.id, group_id: anonymous.id, access_level: Binding.view_access())
  end

  test "GoalCreation operation creates bindings to space", ctx do
    {:ok, goal} = Operately.Operations.GoalCreation.run(ctx.creator, ctx.attrs)

    context = Access.get_context!(goal_id: goal.id)
    full_access = Access.get_group!(group_id: ctx.space.id, tag: :full_access)
    standard = Access.get_group!(group_id: ctx.space.id, tag: :standard)

    assert Access.get_binding(context_id: context.id, group_id: full_access.id, access_level: Binding.full_access())
    assert Access.get_binding(context_id: context.id, group_id: standard.id, access_level: Binding.edit_access())
  end

  test "GoalCreation operation creates bindings to space when it's company space", ctx do
    company_space_id = ctx.company.company_space_id
    attrs = Map.merge(ctx.attrs, %{space_id: company_space_id})

    {:ok, goal} = Operately.Operations.GoalCreation.run(ctx.creator, attrs)

    context = Access.get_context!(goal_id: goal.id)
    full_access = Access.get_group!(group_id: company_space_id, tag: :full_access)
    standard = Access.get_group!(group_id: company_space_id, tag: :standard)

    assert Access.get_binding(context_id: context.id, group_id: full_access.id, access_level: Binding.full_access())
    assert Access.get_binding(context_id: context.id, group_id: standard.id, access_level: Binding.edit_access())
  end

  test "GoalCreation operation creates bindings to reviewer and champion", ctx do
    {:ok, goal} = Operately.Operations.GoalCreation.run(ctx.creator, ctx.attrs)

    context = Access.get_context!(goal_id: goal.id)
    reviewer_group = Access.get_group!(person_id: ctx.reviewer.id)
    champion_group = Access.get_group!(person_id: ctx.champion.id)

    assert Access.get_binding(context_id: context.id, group_id: reviewer_group.id, access_level: Binding.full_access())
    assert Access.get_binding(context_id: context.id, group_id: champion_group.id, access_level: Binding.full_access())
  end

  test "GoalCreation operation creates binding to creator", ctx do
    {:ok, goal} = Operately.Operations.GoalCreation.run(ctx.creator, ctx.attrs)

    context = Access.get_context!(goal_id: goal.id)
    creator_group = Access.get_group!(person_id: ctx.creator.id)

    assert Access.get_binding(context_id: context.id, group_id: creator_group.id, access_level: Binding.full_access())
  end

  test "GoalCreation operation doesn't create separate creator binding when creator is champion", ctx do
    attrs = Map.merge(ctx.attrs, %{champion_id: ctx.creator.id})

    {:ok, goal} = Operately.Operations.GoalCreation.run(ctx.creator, attrs)

    context = Access.get_context!(goal_id: goal.id)
    creator_group = Access.get_group!(person_id: ctx.creator.id)

    assert Access.get_binding(tag: :champion, context_id: context.id, group_id: creator_group.id, access_level: Binding.full_access())

    count =
      from(b in Binding, where: b.context_id == ^context.id and b.group_id == ^creator_group.id)
      |> Repo.aggregate(:count, :id)

    assert count == 1
  end

  test "GoalCreation operation doesn't create separate creator binding when creator is reviewer", ctx do
    attrs = Map.merge(ctx.attrs, %{reviewer_id: ctx.creator.id})

    {:ok, goal} = Operately.Operations.GoalCreation.run(ctx.creator, attrs)

    context = Access.get_context!(goal_id: goal.id)
    creator_group = Access.get_group!(person_id: ctx.creator.id)

    assert Access.get_binding(tag: :reviewer, context_id: context.id, group_id: creator_group.id, access_level: Binding.full_access())

    count =
      from(b in Binding, where: b.context_id == ^context.id and b.group_id == ^creator_group.id)
      |> Repo.aggregate(:count, :id)

    assert count == 1
  end

  test "GoalCreation operation adds tags to reviewer's and champion's bindings", ctx do
    {:ok, goal} = Operately.Operations.GoalCreation.run(ctx.creator, ctx.attrs)

    context = Access.get_context!(goal_id: goal.id)
    reviewer_group = Access.get_group!(person_id: ctx.reviewer.id)
    champion_group = Access.get_group!(person_id: ctx.champion.id)

    assert Access.get_binding(context_id: context.id, group_id: reviewer_group.id)
    assert Access.get_binding(tag: :reviewer, context_id: context.id, group_id: reviewer_group.id, access_level: Binding.full_access())

    assert Access.get_binding(context_id: context.id, group_id: champion_group.id)
    assert Access.get_binding(tag: :champion, context_id: context.id, group_id: champion_group.id, access_level: Binding.full_access())
  end

  test "GoalCreation operation creates activity and notification", ctx do
    {:ok, goal} = Oban.Testing.with_testing_mode(:manual, fn ->
      Operately.Operations.GoalCreation.run(ctx.creator, ctx.attrs)
    end)

    activity = from(a in Activity, where: a.action == "goal_created" and a.content["goal_id"] == ^goal.id) |> Repo.one()
    resource_hub_activities = from(a in Activity, where: a.action == "resource_hub_created" and a.content["goal_id"] == ^goal.id) |> Repo.all()

    assert activity
    assert resource_hub_activities == []
    assert 0 == notifications_count()

    dispatch_activity_notifications(activity.id)

    assert 2 == notifications_count() # 1 reviewer + 1 champion = 2
    assert fetch_notifications(activity.id)
  end

  test "GoalCreation operation notifies people mentioned in the description", ctx do
    mentioned = person_fixture_with_account(%{company_id: ctx.company.id})
    description = RichText.rich_text(mentioned_people: [mentioned]) |> Jason.decode!()
    attrs = Map.put(ctx.attrs, :description, description)

    {:ok, goal} =
      Oban.Testing.with_testing_mode(:manual, fn ->
        Operately.Operations.GoalCreation.run(ctx.creator, attrs)
      end)

    activity = from(a in Activity, where: a.action == "goal_created" and a.content["goal_id"] == ^goal.id) |> Repo.one()

    goal
    |> Operately.Goals.Goal.changeset(%{description: RichText.rich_text("Mention removed before dispatch")})
    |> Operately.Blobs.Attachments.track(nil)
    |> Repo.update!()

    dispatch_activity_notifications(activity.id)

    notified_ids = activity.id |> fetch_notifications() |> Enum.map(& &1.person_id)

    assert mentioned.id in notified_ids
  end
end
