defmodule OperatelyEmail.Emails.ProjectTimelineEditedEmailTest do
  use Operately.DataCase

  import Operately.ActivitiesFixtures
  import Swoosh.TestAssertions

  alias Operately.Repo
  alias Operately.Support.{Factory, QueryCounter}
  alias OperatelyEmail.Emails.ProjectTimelineEditedEmail

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_project(:project, :space)
  end

  test "renders zero, singular and plural durations from persisted dates", ctx do
    for {days, english, portuguese} <- [{0, "0 days", "0 dias"}, {1, "1 day", "1 dia"}, {3, "3 days", "3 dias"}, {7, "1 week", "1 semana"}, {14, "2 weeks", "2 semanas"}] do
      activity =
        activity_fixture(%{
          action: "project_timeline_edited",
          author_id: ctx.creator.id,
          content: %{
            "project_id" => ctx.project.id,
            "new_milestones" => [],
            "old_start_date" => nil,
            "old_end_date" => nil,
            "new_start_date" => "2026-01-01",
            "new_end_date" => Date.add(~D[2026-01-01], days) |> Date.to_iso8601()
          }
        })
        |> Operately.Repo.reload!()

      for {locale, expected} <- [{"en", "The duration is now #{english}."}, {"pt_BR", "A duração agora é #{portuguese}."}] do
        Gettext.with_locale(OperatelyWeb.Gettext, locale, fn ->
          ProjectTimelineEditedEmail.send(ctx.creator, activity)
        end)

        assert_email_sent(fn email -> String.contains?(email.html_body, expected) end)
      end
    end
  end

  test "loads multiple milestones once and renders current titles in activity order, including duplicates", ctx do
    ctx =
      ctx
      |> Factory.add_project_milestone(:alpha, :project, title: "Alpha launch")
      |> Factory.add_project_milestone(:beta, :project, title: "Beta launch")
      |> Factory.add_project_milestone(:gamma, :project, title: "Gamma launch")

    activity =
      timeline_activity(ctx, [
        %{"milestone_id" => ctx.gamma.id, "title" => "Outdated title"},
        %{"milestone_id" => ctx.alpha.id},
        %{"milestone_id" => ctx.beta.id},
        %{"milestone_id" => ctx.alpha.id}
      ])

    {_, selects} = QueryCounter.count_selects(["project_milestones"], fn -> ProjectTimelineEditedEmail.send(ctx.creator, activity) end)

    assert selects["project_milestones"] == 1

    assert_email_sent(fn email ->
      Regex.scan(~r/Alpha launch|Beta launch|Gamma launch|Outdated title/, email.html_body)
      |> List.flatten() == ["Gamma launch", "Alpha launch", "Beta launch", "Alpha launch"]
    end)
  end

  test "does not query milestones when the activity list is empty", ctx do
    activity = timeline_activity(ctx, [])

    {_, selects} = QueryCounter.count_selects(["project_milestones"], fn -> ProjectTimelineEditedEmail.send(ctx.creator, activity) end)

    assert Map.get(selects, "project_milestones", 0) == 0
    assert_email_sent(to: ctx.creator.email)
  end

  test "raises before sending when a milestone no longer exists", ctx do
    ctx = Factory.add_project_milestone(ctx, :existing, :project)
    activity = timeline_activity(ctx, [%{"milestone_id" => ctx.existing.id}, %{"milestone_id" => Ecto.UUID.generate()}])

    {_, selects} =
      QueryCounter.count_selects(["project_milestones"], fn ->
        assert_raise Ecto.NoResultsError, fn -> ProjectTimelineEditedEmail.send(ctx.creator, activity) end
      end)

    assert selects["project_milestones"] == 1
    refute_email_sent()
  end

  test "raises before sending when a milestone was deleted", ctx do
    ctx =
      ctx
      |> Factory.add_project_milestone(:existing, :project)
      |> Factory.add_project_milestone(:deleted, :project)

    Repo.delete!(ctx.deleted)
    activity = timeline_activity(ctx, [%{"milestone_id" => ctx.existing.id}, %{"milestone_id" => ctx.deleted.id}])

    {_, selects} =
      QueryCounter.count_selects(["project_milestones"], fn ->
        assert_raise Ecto.NoResultsError, fn -> ProjectTimelineEditedEmail.send(ctx.creator, activity) end
      end)

    assert selects["project_milestones"] == 1
    refute_email_sent()
  end

  test "buffered timelines localize both calendar dates", ctx do
    activity = activity_fixture(%{
      action: "project_timeline_edited",
      author_id: ctx.creator.id,
      content: %{"project_id" => ctx.project.id, "new_start_date" => "2026-01-01", "new_end_date" => "2026-02-02"}
    })
    for {locale, start_date, end_date} <- [{"en", "Jan 1, 2026", "Feb 2, 2026"}, {"pt_BR", "1 de jan. de 2026", "2 de fev. de 2026"}] do
      item = Gettext.with_locale(OperatelyWeb.Gettext, locale, fn -> ProjectTimelineEditedEmail.buffered_item(ctx.creator, activity) end)
      assert item.headline =~ start_date
      assert item.headline =~ end_date
      assert item.parent_name == ctx.project.name
    end
  end

  defp timeline_activity(ctx, new_milestones) do
    activity_fixture(%{
      action: "project_timeline_edited",
      author_id: ctx.creator.id,
      content: %{
        "project_id" => ctx.project.id,
        "new_milestones" => new_milestones,
        "old_start_date" => nil,
        "old_end_date" => nil,
        "new_start_date" => nil,
        "new_end_date" => nil
      }
    })
    |> Repo.reload!()
  end
end
