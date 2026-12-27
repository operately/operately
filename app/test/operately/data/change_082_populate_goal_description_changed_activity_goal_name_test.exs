defmodule Operately.Data.Change082PopulateGoalDescriptionChangedActivityGoalNameTest do
  use Operately.DataCase

  alias Operately.Activities.Activity
  alias Operately.Data.Change082PopulateGoalDescriptionChangedActivityGoalName
  alias Operately.Repo
  alias Operately.Support.QueryCounter

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_goal(:goal, :space, name: "Test Goal")
  end

  test "adds the goal name with one goal SELECT for a single activity", ctx do
    activity = create_activity(ctx, %{"goal_id" => ctx.goal.id})

    assert count_goal_selects() == 1
    assert activity_content(activity) == Map.put(activity.content, "goal_name", ctx.goal.name)
  end

  test "loads repeated and distinct goal IDs in one SELECT", ctx do
    ctx = Factory.add_goal(ctx, :other_goal, :space, name: "Other Goal")
    first = create_activity(ctx, %{"goal_id" => ctx.goal.id})
    repeated = create_activity(ctx, %{"goal_id" => ctx.goal.id})
    uppercase = create_activity(ctx, %{"goal_id" => String.upcase(ctx.goal.id)})
    distinct = create_activity(ctx, %{"goal_id" => ctx.other_goal.id})

    assert count_goal_selects() == 1

    expected = [
      {first, Map.put(first.content, "goal_name", ctx.goal.name)},
      {repeated, Map.put(repeated.content, "goal_name", ctx.goal.name)},
      {uppercase, Map.put(uppercase.content, "goal_name", ctx.goal.name)},
      {distinct, Map.put(distinct.content, "goal_name", ctx.other_goal.name)}
    ]

    for {activity, content} <- expected, do: assert(activity_content(activity) == content)

    assert count_goal_selects() == 0

    for {activity, content} <- expected, do: assert(activity_content(activity) == content)
  end

  test "preserves existing names and skips the goal SELECT when there are no eligible IDs", ctx do
    named = create_activity(ctx, %{"goal_id" => ctx.goal.id, "goal_name" => "Existing"})
    nil_name = create_activity(ctx, %{"goal_id" => ctx.goal.id, "goal_name" => nil})
    absent_id = create_activity(ctx, %{})

    assert count_goal_selects() == 0
    assert activity_content(named) == named.content
    assert activity_content(nil_name) == nil_name.content
    assert activity_content(absent_id) == Map.put(absent_id.content, "goal_name", nil)
  end

  test "sets goal_name to nil when the goal is missing", ctx do
    activity = create_activity(ctx, %{"goal_id" => Ecto.UUID.generate()})

    Change082PopulateGoalDescriptionChangedActivityGoalName.run()

    assert activity_content(activity) == Map.put(activity.content, "goal_name", nil)
  end

  defp count_goal_selects do
    {_, counts} = QueryCounter.count_selects(["goals"], &Change082PopulateGoalDescriptionChangedActivityGoalName.run/0)

    Map.get(counts, "goals", 0)
  end

  defp activity_content(activity), do: Repo.get!(Activity, activity.id).content

  defp create_activity(ctx, overrides) do
    content = %{
      "company_id" => ctx.company.id,
      "space_id" => ctx.space.id,
      "old_description" => %{"type" => "doc", "content" => []},
      "new_description" => %{"type" => "doc", "content" => []},
      "has_description" => true
    }

    Repo.insert!(%Activity{
      action: "goal_description_changed",
      author_id: ctx.creator.id,
      content: Map.merge(content, overrides)
    })
  end
end
