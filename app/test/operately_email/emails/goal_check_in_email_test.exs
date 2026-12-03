defmodule OperatelyEmail.Emails.GoalCheckInEmailTest do
  use Operately.DataCase

  import Operately.ActivitiesFixtures
  import Swoosh.TestAssertions

  alias Operately.Access.Binding
  alias OperatelyEmail.Emails.GoalCheckInEmail
  alias Operately.Support.Factory

  setup ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_company_owner(:owner)
      |> Factory.add_space(:space)
      |> Factory.add_space_member(:champion, :space)
      |> Factory.add_space_member(:reviewer, :space)
      |> Factory.add_space_member(:editor, :space)
      |> Factory.add_goal(:goal, :space, champion: :champion, reviewer: :reviewer, space_access: Binding.edit_access())
      |> Factory.add_goal_update(:check_in, :goal, :champion)

    {:ok, ctx}
  end

  test "email includes manual targets and the saved reading visible to the recipient", ctx do
    ctx = Factory.add_space(ctx, :metrics, company_permissions: Binding.no_access())
    kpi = Operately.KpisFixtures.kpi_fixture(ctx.creator, space_id: ctx.metrics.id)
    entry = Operately.KpisFixtures.kpi_entry_fixture(ctx.creator, kpi, period: ~D[2026-10-01], value: 120)

    ctx =
      ctx
      |> Factory.add_goal_target(:measured, :goal, name: "Private reading", kpi_id: kpi.id, baseline_period: entry.period)
      |> Factory.add_goal_target(:manual, :goal, name: "Manual progress")
      |> Factory.add_goal_update(:published, :goal, :champion)

    assert {:ok, _} = Operately.Kpis.edit_entry(ctx.creator, kpi, entry, %{value: 180})
    send_check_in_email(ctx, ctx.creator, ctx.published)
    assert_email_sent(fn email -> email.html_body =~ "Private reading - 120" and email.html_body =~ ctx.manual.name end)

    send_check_in_email(ctx, ctx.champion, ctx.published)
    assert_email_sent(fn email -> email.html_body =~ ctx.manual.name and not (email.html_body =~ ctx.measured.name) end)
  end

  test "reviewer gets an Acknowledge CTA with the auto-ack URL", ctx do
    send_check_in_email(ctx, ctx.reviewer)
    assert_acknowledge_email()
  end

  test "champion gets a View check-in CTA when they authored the check-in", ctx do
    send_check_in_email(ctx, ctx.champion)
    assert_view_check_in_email()
  end

  test "reviewer gets a View check-in CTA when they authored the check-in", ctx do
    ctx = Factory.add_goal_update(ctx, :reviewer_check_in, :goal, :reviewer)

    send_check_in_email(ctx, ctx.reviewer, ctx.reviewer_check_in)
    assert_view_check_in_email()
  end

  test "champion gets an Acknowledge CTA when they did not author the check-in", ctx do
    ctx = Factory.add_goal_update(ctx, :editor_check_in, :goal, :editor)

    send_check_in_email(ctx, ctx.champion, ctx.editor_check_in)
    assert_acknowledge_email()
  end

  test "champion gets an Acknowledge CTA when the reviewer authored the check-in", ctx do
    ctx = Factory.add_goal_update(ctx, :reviewer_check_in, :goal, :reviewer)

    send_check_in_email(ctx, ctx.champion, ctx.reviewer_check_in)
    assert_acknowledge_email()
  end

  test "company owner still gets a View check-in CTA when the reviewer authored the check-in", ctx do
    ctx = Factory.add_goal_update(ctx, :reviewer_check_in, :goal, :reviewer)

    send_check_in_email(ctx, ctx.owner, ctx.reviewer_check_in)
    assert_view_check_in_email()
  end

  test "company owner gets a View check-in CTA", ctx do
    send_check_in_email(ctx, ctx.owner)
    assert_view_check_in_email()
  end

  test "space member with edit access gets a View check-in CTA", ctx do
    send_check_in_email(ctx, ctx.editor)
    assert_view_check_in_email()
  end

  test "non-reviewer and non-champion recipients get a View check-in CTA when the goal has no reviewer", ctx do
    {:ok, _} = Operately.Goals.update_goal(ctx.goal, %{reviewer_id: nil})

    send_check_in_email(ctx, ctx.champion)
    assert_view_check_in_email()

    send_check_in_email(ctx, ctx.owner)
    assert_view_check_in_email()

    send_check_in_email(ctx, ctx.editor)
    assert_view_check_in_email()
  end

  test "champion gets an Acknowledge CTA when there is no reviewer and they did not author the check-in", ctx do
    {:ok, _} = Operately.Goals.update_goal(ctx.goal, %{reviewer_id: nil})
    ctx = Factory.add_goal_update(ctx, :editor_check_in, :goal, :editor)

    send_check_in_email(ctx, ctx.champion, ctx.editor_check_in)
    assert_acknowledge_email()
  end

  test "skips email and digest item when the check-in was deleted", ctx do
    activity = check_in_activity(ctx.check_in)
    {:ok, _} = Operately.Operations.GoalCheckInDeleting.run(ctx.check_in)
    flush_emails()

    assert :skip = GoalCheckInEmail.send(ctx.reviewer, activity)
    assert :skip = GoalCheckInEmail.buffered_item(ctx.reviewer, activity)
    refute_email_sent()
  end

  test "skips email and digest item when the recipient cannot access the check-in", ctx do
    ctx =
      ctx
      |> Factory.add_company_member(:outsider)
      |> Factory.add_goal(:private_goal, :space, company_access: Binding.no_access())
      |> Factory.add_goal_update(:private_check_in, :private_goal, :creator)

    activity = check_in_activity(ctx.private_check_in)
    flush_emails()

    assert :skip = GoalCheckInEmail.send(ctx.outsider, activity)
    assert :skip = GoalCheckInEmail.buffered_item(ctx.outsider, activity)
    refute_email_sent()
  end

  test "builds a digest item for an accessible check-in", ctx do
    item = GoalCheckInEmail.buffered_item(ctx.reviewer, check_in_activity(ctx.check_in))

    assert item.parent_id == ctx.goal.id
    assert item.parent_type == :goal
    assert item.item_url =~ OperatelyWeb.Paths.goal_check_in_path(ctx.company, ctx.check_in)
  end

  defp send_check_in_email(ctx, person), do: send_check_in_email(ctx, person, ctx.check_in)

  defp send_check_in_email(_ctx, person, update) do
    activity = check_in_activity(update)

    flush_emails()
    GoalCheckInEmail.send(person, activity)
  end

  defp check_in_activity(update) do
    activity_fixture(%{
      author_id: update.author_id,
      action: "goal_check_in",
      content: %{
        "update_id" => update.id,
        "goal_id" => update.goal_id
      }
    })
  end

  defp assert_acknowledge_email do
    assert_email_sent(fn email ->
      assert email.html_body =~ ">Acknowledge</a>"
      assert email.html_body =~ "acknowledge=true"
      assert email.text_body =~ "Acknowledge:"
      refute email.html_body =~ ">View check-in</a>"
      true
    end)
  end

  defp assert_view_check_in_email do
    assert_email_sent(fn email ->
      assert email.html_body =~ ">View check-in</a>"
      assert email.text_body =~ "View check-in:"
      refute email.html_body =~ ">Acknowledge</a>"
      refute email.html_body =~ "acknowledge=true"
      refute email.text_body =~ "Acknowledge:"
      true
    end)
  end

  defp flush_emails do
    receive do
      {:email, _email} -> flush_emails()
      {:emails, _emails} -> flush_emails()
    after
      0 -> :ok
    end
  end
end
