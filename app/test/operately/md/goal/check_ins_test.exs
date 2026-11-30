defmodule Operately.MD.Goal.CheckInsTest do
  use Operately.DataCase, async: true

  alias Operately.MD.Goal.CheckIns
  alias Operately.Repo
  alias Operately.Support.Factory
  alias Operately.Support.RichText

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:marketing)
    |> Factory.add_goal(:goal, :marketing)
    |> Factory.add_company_member(:reviewer)
  end

  describe "render/1" do
    test "renders empty state when no check-ins", _ctx do
      result = CheckIns.render([])

      assert result == """
             ## Check-ins

             _No check-ins yet._
             """
    end

    test "renders basic check-in with message", ctx do
      ctx = Factory.add_goal_update(ctx, :update, :goal, :creator)
      # Preload the author
      update = Operately.Repo.preload(ctx.update, [:author])

      result = CheckIns.render([update])
      expected_date = Operately.Time.as_date(Operately.Drafts.display_date(update)) |> Date.to_iso8601()

      assert result =~ "## Check-ins"
      assert result =~ "### Check-in on #{expected_date}"
      assert result =~ "Author: #{ctx.creator.full_name}"
      assert result =~ "#### Overview"
      assert result =~ "#### Key wins, obstacles and needs"
    end

    test "renders published_at instead of inserted_at for published drafts", ctx do
      ctx = Factory.add_goal_update(ctx, :update, :goal, :creator)

      {:ok, update} =
        Ecto.Changeset.change(ctx.update, %{
          inserted_at: ~N[2026-01-01 10:00:00],
          published_at: ~U[2026-01-05 10:00:00Z]
        })
        |> Operately.Repo.update()

      update = Operately.Repo.preload(update, [:author])
      result = CheckIns.render([update])

      assert result =~ "### Check-in on 2026-01-05"
      refute result =~ "### Check-in on 2026-01-01"
    end

    test "renders check-in with on_track status", ctx do
      ctx = Factory.add_goal_update(ctx, :update, :goal, :creator, status: "on_track")
      update = Operately.Repo.preload(ctx.update, [:author])

      result = CheckIns.render([update])

      assert result =~ "🟢 **On Track** - The goal is progressing as planned."
    end

    test "renders check-in with caution status", ctx do
      ctx = Factory.add_goal_update(ctx, :update, :goal, :creator, status: "caution")
      update = Operately.Repo.preload(ctx.update, [:author])

      result = CheckIns.render([update])

      assert result =~ "🟡 **Needs Attention** - The goal needs attention due to emerging risks or delays."
    end

    test "renders check-in with off_track status", ctx do
      ctx = Factory.add_goal_update(ctx, :update, :goal, :creator, status: "off_track")
      update = Operately.Repo.preload(ctx.update, [:author])

      result = CheckIns.render([update])

      assert result =~ "🔴 **Off Track** - The goal is off track due to significant problems affecting success."
    end

    test "renders check-in with targets", ctx do
      ctx =
        ctx
        |> Factory.add_goal_target(:target1, :goal, name: "Revenue Growth", from: 0, to: 1_000_000, value: 750_000)
        |> Factory.add_goal_target(:target2, :goal, name: "User Acquisition", from: 0, to: 10000, value: 8500)

      # Preload the goal with targets
      goal = Operately.Repo.preload(ctx.goal, [:targets])
      ctx = Map.put(ctx, :goal, goal)
      ctx = Factory.add_goal_update(ctx, :update, :goal, :creator)

      # Preload the author and mock the targets on the update
      update = Operately.Repo.preload(ctx.update, [:author])
      update_with_targets = Map.put(update, :targets, goal.targets)

      result = CheckIns.render([update_with_targets])

      assert result =~ "#### Targets"
      assert result =~ "- Revenue Growth"
      assert result =~ "- User Acquisition"
    end

    test "renders check-in with targets showing value differences", ctx do
      ctx = Factory.add_goal_update(ctx, :update, :goal, :creator)
      
      # Create update targets with previous values to show diffs
      update_targets = [
        %Operately.Goals.Update.Target{
          id: "target-1",
          name: "Revenue Growth",
          value: 850_000.0,
          previous_value: 750_000.0,
          unit: "USD",
          from: 0.0,
          to: 1_000_000.0,
          index: 0
        },
        %Operately.Goals.Update.Target{
          id: "target-2", 
          name: "User Acquisition",
          value: 8200.0,
          previous_value: 8500.0,
          unit: "users",
          from: 0.0,
          to: 10000.0,
          index: 1
        },
        %Operately.Goals.Update.Target{
          id: "target-3",
          name: "Conversion Rate",
          value: 5.25,
          previous_value: 5.25,
          unit: "%",
          from: 0.0,
          to: 10.0,
          index: 2
        }
      ]

      # Preload the author and add the update targets
      update = Operately.Repo.preload(ctx.update, [:author])
      update_with_targets = Map.put(update, :targets, update_targets)

      result = CheckIns.render([update_with_targets])

      assert result =~ "#### Targets"
      assert result =~ "- Revenue Growth - 850000 USD (+100000)"
      assert result =~ "- User Acquisition - 8200 users (-300)"
      assert result =~ "- Conversion Rate - 5.25%"
      refute result =~ "Conversion Rate - 5.25% (+0)"
    end

    test "renders check-in with targets handling decimal formatting", ctx do
      ctx = Factory.add_goal_update(ctx, :update, :goal, :creator)
      
      # Test various decimal scenarios
      update_targets = [
        %Operately.Goals.Update.Target{
          id: "target-1",
          name: "Percentage A",
          value: 15.5,
          previous_value: 12.75,
          unit: "%",
          from: 0.0,
          to: 20.0,
          index: 0
        },
        %Operately.Goals.Update.Target{
          id: "target-2", 
          name: "Percentage B",
          value: 10.0,
          previous_value: 8.5,
          unit: "%",
          from: 0.0,
          to: 15.0,
          index: 1
        },
        %Operately.Goals.Update.Target{
          id: "target-3",
          name: "Large Number",
          value: 1500000.0,
          previous_value: 1450000.0,
          unit: "USD",
          from: 0.0,
          to: 2000000.0,
          index: 2
        }
      ]

      # Preload the author and add the update targets
      update = Operately.Repo.preload(ctx.update, [:author])
      update_with_targets = Map.put(update, :targets, update_targets)

      result = CheckIns.render([update_with_targets])

      assert result =~ "#### Targets"
      assert result =~ "- Percentage A - 15.5% (+2.75)"
      assert result =~ "- Percentage B - 10% (+1.5)"
      assert result =~ "- Large Number - 1500000 USD (+50000)"
    end

    test "renders check-in with checklist", ctx do
      ctx =
        ctx
        |> Factory.add_goal_check(:check1, :goal, name: "Complete market research", completed: true, index: 1)
        |> Factory.add_goal_check(:check2, :goal, name: "Launch MVP", completed: false, index: 2)
        |> Factory.add_goal_check(:check3, :goal, name: "Gather user feedback", completed: false, index: 3)

      # Preload the goal with checks
      goal = Operately.Repo.preload(ctx.goal, [:checks])
      ctx = Map.put(ctx, :goal, goal)
      ctx = Factory.add_goal_update(ctx, :update, :goal, :creator)

      # Preload the author and mock the checks on the update
      update = Operately.Repo.preload(ctx.update, [:author])
      update_with_checks = Map.put(update, :checks, goal.checks)

      result = CheckIns.render([update_with_checks])

      assert result =~ "#### Checklist"
      assert result =~ "- [x] Complete market research"
      assert result =~ "- [ ] Launch MVP"
      assert result =~ "- [ ] Gather user feedback"
    end

    test "renders check-in with comments", ctx do
      ctx = Factory.add_goal_update(ctx, :update, :goal, :creator)
      # Preload the author and goal for the update (needed for comment creation)
      update = Operately.Repo.preload(ctx.update, [:author, :goal])
      ctx = Map.put(ctx, :update, update)

      # Add a comment to the check-in using Factory
      ctx = Factory.add_comment(ctx, :comment, :update, creator: ctx.reviewer)

      result = CheckIns.render([update])
      expected_date = Operately.Time.as_date(ctx.comment.inserted_at) |> Date.to_iso8601()

      assert result =~ "#### Comments"
      assert result =~ "**#{ctx.reviewer.full_name}** on #{expected_date}:"
      assert result =~ "Content"
    end

    test "keeps comments with their check-ins and orders them by creation time", ctx do
      ctx =
        ctx
        |> Factory.add_goal_update(:first, :goal, :creator)
        |> Factory.add_goal_update(:empty, :goal, :creator)
        |> Factory.add_goal_update(:last, :goal, :creator)

      first = Repo.preload(ctx.first, [:author, :goal, :comments])
      empty = Repo.preload(ctx.empty, :author)
      last = Repo.preload(ctx.last, [:author, :goal])

      first = update_message(first, "First check-in")
      empty = update_message(empty, "Empty check-in")
      last = update_message(last, "Last check-in")

      ctx = %{ctx | first: first, empty: empty, last: last}
      ctx = Factory.add_comment(ctx, :late, :first, creator: ctx.reviewer, content: RichText.rich_text("Late comment"))
      ctx = Factory.add_comment(ctx, :early, :first, creator: ctx.creator, content: RichText.rich_text("Early comment"))
      ctx = Factory.add_comment(ctx, :other, :last, creator: ctx.reviewer, content: RichText.rich_text("Other comment"))

      set_comment_time(ctx.late, ~N[2026-01-03 10:00:00])
      set_comment_time(ctx.early, ~N[2026-01-01 10:00:00])

      # The previously loaded empty association must not hide new comments.
      result = CheckIns.render([last, empty, first])
      [last_section, empty_section, first_section] = String.split(result, ~r/(?=### Check-in on )/) |> tl()

      assert last_section =~ "Last check-in"
      assert last_section =~ "Other comment"
      refute last_section =~ "Early comment"
      assert empty_section =~ "Empty check-in"
      refute empty_section =~ "#### Comments"
      assert first_section =~ "First check-in"
      assert first_section =~ "**#{ctx.creator.full_name}** on 2026-01-01:"
      assert first_section =~ "**#{ctx.reviewer.full_name}** on 2026-01-03:"
      assert first_section =~ "Early comment"
      assert first_section =~ "Late comment"
      refute first_section =~ "Other comment"
      assert before?(first_section, "Early comment", "Late comment")
    end

    test "comment and author query counts stay fixed as check-ins grow", ctx do
      ctx =
        ctx
        |> Factory.add_goal_update(:first, :goal, :creator)
        |> Factory.add_goal_update(:second, :goal, :creator)
        |> Factory.add_goal_update(:third, :goal, :creator)
        |> Factory.add_goal_update(:fourth, :goal, :creator)

      check_ins = Repo.preload([ctx.first, ctx.second, ctx.third, ctx.fourth], [:author, :goal])

      Enum.each(check_ins, fn check_in ->
        comment_ctx = Map.put(ctx, :check_in, check_in)
        Factory.add_comment(comment_ctx, :comment, :check_in, creator: ctx.reviewer)
      end)

      assert measure_comment_queries(fn -> CheckIns.render([]) end) == []
      assert measure_comment_queries(fn -> CheckIns.render([hd(check_ins)]) end) |> Enum.frequencies() == %{"comments" => 1, "people" => 1}
      assert measure_comment_queries(fn -> CheckIns.render(check_ins) end) |> Enum.frequencies() == %{"comments" => 1, "people" => 1}
    end

    test "renders multiple check-ins in chronological order", ctx do
      # Create first check-in
      ctx = Factory.add_goal_update(ctx, :update1, :goal, :creator, status: "on_track")

      # Create second check-in
      ctx = Factory.add_goal_update(ctx, :update2, :goal, :creator, status: "caution")

      # Preload authors
      update1 = Operately.Repo.preload(ctx.update1, [:author])
      update2 = Operately.Repo.preload(ctx.update2, [:author])

      result = CheckIns.render([update1, update2])

      # Should contain both check-ins
      assert result =~ "🟢 **On Track** - The goal is progressing as planned."
      assert result =~ "🟡 **Needs Attention** - The goal needs attention due to emerging risks or delays."

      # Should have proper structure
      update1_date = Operately.Time.as_date(ctx.update1.inserted_at) |> Date.to_iso8601()
      update2_date = Operately.Time.as_date(ctx.update2.inserted_at) |> Date.to_iso8601()

      assert result =~ "### Check-in on #{update1_date}"
      assert result =~ "### Check-in on #{update2_date}"
    end

    test "renders comprehensive check-in with all elements", ctx do
      # Set up goal with targets and checks
      ctx =
        ctx
        |> Factory.add_goal_target(:target1, :goal, name: "Revenue", from: 0, to: 100_000, value: 50000)
        |> Factory.add_goal_check(:check1, :goal, name: "Research done", completed: true, index: 1)
        |> Factory.add_goal_check(:check2, :goal, name: "MVP ready", completed: false, index: 2)

      goal = Operately.Repo.preload(ctx.goal, [:targets, :checks])
      ctx = Map.put(ctx, :goal, goal)
      ctx = Factory.add_goal_update(ctx, :update, :goal, :creator, status: "caution")

      # Preload the author and goal and mock the associations on the update
      update = Operately.Repo.preload(ctx.update, [:author, :goal])

      update_with_data =
        update
        |> Map.put(:targets, goal.targets)
        |> Map.put(:checks, goal.checks)

      ctx = Map.put(ctx, :update, update)

      # Add a comment using Factory
      ctx = Factory.add_comment(ctx, :comment, :update, creator: ctx.reviewer)

      result = CheckIns.render([update_with_data])
      expected_date = Operately.Time.as_date(ctx.update.inserted_at) |> Date.to_iso8601()

      # Check all sections are present
      assert result =~ "## Check-ins"
      assert result =~ "### Check-in on #{expected_date}"
      assert result =~ "Author: #{ctx.creator.full_name}"
      assert result =~ "#### Overview"
      assert result =~ "🟡 **Needs Attention**"
      assert result =~ "#### Targets"
      assert result =~ "- Revenue"
      assert result =~ "#### Checklist"
      assert result =~ "- [x] Research done"
      assert result =~ "- [ ] MVP ready"
      assert result =~ "#### Key wins, obstacles and needs"
      assert result =~ "#### Comments"
      assert result =~ "Content"
    end

    test "handles check-in without targets or checklist gracefully", ctx do
      ctx = Factory.add_goal_update(ctx, :update, :goal, :creator)

      # Preload the author and explicitly set nil targets and checks.
      update = Operately.Repo.preload(ctx.update, [:author])

      update_with_empty_data =
        update
        |> Map.put(:targets, nil)
        |> Map.put(:checks, nil)

      result = CheckIns.render([update_with_empty_data])

      # Should not have target or checklist sections
      refute result =~ "#### Targets"
      refute result =~ "#### Checklist"

      # But should have other sections
      assert result =~ "#### Overview"
      assert result =~ "#### Key wins, obstacles and needs"
    end

    test "renders check-in with rich text message", ctx do
      rich_message = Operately.Support.RichText.rich_text("We made **great progress** this week with the new features.")
      ctx = Factory.add_goal_update(ctx, :update, :goal, :creator, message: rich_message)

      # Preload the author
      update = Operately.Repo.preload(ctx.update, [:author])

      result = CheckIns.render([update])

      # Just check that we have the key wins section and some content
      assert result =~ "#### Key wins, obstacles and needs"
    end

    test "renders check-in with embedded Update.Check structs", ctx do
      ctx = Factory.add_goal_update(ctx, :update, :goal, :creator)
      update = Operately.Repo.preload(ctx.update, [:author])

      # Simulate embedded Update.Check structs as they would come from the API
      embedded_checks = [
        %Operately.Goals.Update.Check{
          id: "check-1",
          name: "API embedded check",
          completed: true,
          index: 1
        },
        %Operately.Goals.Update.Check{
          id: "check-2",
          name: "Another embedded check",
          completed: false,
          index: 2
        }
      ]

      update_with_embedded_checks = Map.put(update, :checks, embedded_checks)

      result = CheckIns.render([update_with_embedded_checks])

      assert result =~ "#### Checklist"
      assert result =~ "- [x] API embedded check"
      assert result =~ "- [ ] Another embedded check"
    end
  end

  defp update_message(update, text) do
    update
    |> Ecto.Changeset.change(message: RichText.rich_text(text))
    |> Repo.update!()
  end

  defp set_comment_time(comment, inserted_at) do
    comment
    |> Ecto.Changeset.change(inserted_at: inserted_at)
    |> Repo.update!()
  end

  defp before?(text, first, second) do
    {first_position, _} = :binary.match(text, first)
    {second_position, _} = :binary.match(text, second)
    first_position < second_position
  end

  defp measure_comment_queries(render) do
    handler_id = {__MODULE__, make_ref()}
    caller = self()

    :telemetry.attach(
      handler_id,
      [:operately, :repo, :query],
      fn _, _, metadata, _ ->
        if self() == caller && metadata.source in ["comments", "people"] do
          send(caller, {:check_in_query, handler_id, metadata.source})
        end
      end,
      nil
    )

    try do
      render.()
      collect_comment_queries(handler_id)
    after
      :telemetry.detach(handler_id)
    end
  end

  defp collect_comment_queries(handler_id) do
    receive do
      {:check_in_query, ^handler_id, source} -> [source | collect_comment_queries(handler_id)]
    after
      0 -> []
    end
  end
end
