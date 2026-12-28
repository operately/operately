defmodule Operately.Data.Change031AddRetrospectiveToProjectClosedActivityTest do
  use Operately.DataCase

  alias Operately.Activities.Activity
  alias Operately.Data.Change031AddRetrospectiveToProjectClosedActivity, as: Backfill
  alias Operately.Repo
  alias Operately.Support.QueryCounter

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:engineering)
    |> Factory.add_space(:marketing)
    |> Factory.add_project(:website, :engineering)
    |> Factory.add_project(:campaign, :marketing)
    |> Factory.add_project(:open_project, :engineering)
    |> Factory.add_project_retrospective(:website_retrospective, :website, :creator)
    |> Factory.add_project_retrospective(:campaign_retrospective, :campaign, :creator)
  end

  test "backfills one or many activities in two SELECTs and preserves their content", ctx do
    website_closure = insert_legacy_activity(ctx, ctx.website.id)
    {{:ok, :ok}, single_selects} = QueryCounter.count_selects(:all, &Backfill.run/0)
    assert_backfilled(website_closure, ctx.engineering, ctx.website_retrospective)

    repeated_closure = insert_legacy_activity(ctx, ctx.website.id)
    campaign_closure = insert_legacy_activity(ctx, ctx.campaign.id)
    missing_project = insert_legacy_activity(ctx, Ecto.UUID.generate())
    missing_retrospective = insert_legacy_activity(ctx, ctx.open_project.id)
    {{:ok, :ok}, many_selects} = QueryCounter.count_selects(:all, &Backfill.run/0)

    assert {Enum.sum(Map.values(single_selects)), Enum.sum(Map.values(many_selects))} == {2, 2}

    assert_backfilled(website_closure, ctx.engineering, ctx.website_retrospective)
    assert_backfilled(repeated_closure, ctx.engineering, ctx.website_retrospective)
    assert_backfilled(campaign_closure, ctx.marketing, ctx.campaign_retrospective)
    assert Repo.reload!(missing_project).content == missing_project.content
    assert Repo.reload!(missing_retrospective).content == missing_retrospective.content
  end

  defp insert_legacy_activity(ctx, project_id) do
    Repo.insert!(%Activity{
      action: "project_closed",
      author_id: ctx.creator.id,
      content: %{"company_id" => ctx.company.id, "project_id" => project_id}
    })
  end

  defp assert_backfilled(activity, space, retrospective) do
    expected_content = Map.merge(activity.content, %{"space_id" => space.id, "retrospective_id" => retrospective.id})
    assert Repo.reload!(activity).content == expected_content
  end
end
