defmodule Operately.Data.Change045UpdateResourceHubActivitiesAccessContextTest do
  use Operately.DataCase

  alias Operately.Access
  alias Operately.Activities.Activity
  alias Operately.Data.Change045UpdateResourceHubActivitiesAccessContext, as: Backfill
  alias Operately.Support.QueryCounter

  setup ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.preload(:space, :access_context)
      |> Factory.fetch_default_resource_hub(:hub, :space)
      |> Factory.add_folder(:folder, :hub)

    Map.put(ctx, :company_context, Access.get_context!(company_id: ctx.company.id))
  end

  test "loads activities and contexts once for one or many resource hub activities", ctx do
    ctx =
      ctx
      |> Factory.add_space(:other_space)
      |> Factory.preload(:other_space, :access_context)
      |> Factory.fetch_default_resource_hub(:other_hub, :other_space)
      |> Factory.add_folder(:other_folder, :other_hub)

    unrelated = insert_activity(ctx, "space_added", %{space_id: ctx.space.id})
    first = insert_hub_activity(ctx, ctx.hub, ctx.folder, ctx.space.id)
    {{:ok, :ok}, single_selects} = QueryCounter.count_selects(&Backfill.run/0)

    backfilled = Repo.reload!(first)
    assert backfilled.access_context_id == ctx.space.access_context.id
    assert NaiveDateTime.after?(backfilled.updated_at, first.updated_at)

    # Give the already mapped activity an older timestamp so an extra write is visible.
    backfilled |> change(updated_at: first.updated_at) |> Repo.update!()

    same_space = insert_hub_activity(ctx, ctx.hub, ctx.folder, String.upcase(ctx.space.id))
    other_space = insert_hub_activity(ctx, ctx.other_hub, ctx.other_folder, ctx.other_space.id)
    {{:ok, :ok}, many_selects} = QueryCounter.count_selects(&Backfill.run/0)

    assert single_selects == %{"activities" => 1, "access_contexts" => 1}
    assert many_selects == single_selects

    reloaded_first = Repo.reload!(first)
    assert reloaded_first.access_context_id == ctx.space.access_context.id
    assert reloaded_first.updated_at == first.updated_at
    assert Repo.reload!(same_space).access_context_id == ctx.space.access_context.id
    assert Repo.reload!(other_space).access_context_id == ctx.other_space.access_context.id
    assert Repo.reload!(unrelated).access_context_id == ctx.company_context.id
  end

  test "skips the context query when no activities have a resource hub", ctx do
    unrelated = insert_activity(ctx, "space_added", %{space_id: ctx.space.id})

    assert {{:ok, :ok}, %{"activities" => 1}} == QueryCounter.count_selects(&Backfill.run/0)
    assert Repo.reload!(unrelated).access_context_id == ctx.company_context.id
  end

  test "leaves all activities unchanged when a space has no context", ctx do
    valid = insert_hub_activity(ctx, ctx.hub, ctx.folder, ctx.space.id)
    missing_space_id = Ecto.UUID.generate()
    invalid = insert_hub_activity(ctx, ctx.hub, ctx.folder, missing_space_id)

    assert_raise RuntimeError, "No access context found for space #{missing_space_id}", &Backfill.run/0

    assert Repo.reload!(valid).access_context_id == ctx.company_context.id
    assert Repo.reload!(invalid).access_context_id == ctx.company_context.id
  end

  test "leaves all activities unchanged when an activity has no space ID", ctx do
    valid = insert_hub_activity(ctx, ctx.hub, ctx.folder, ctx.space.id)
    invalid = insert_hub_activity(ctx, ctx.hub, ctx.folder, nil)

    assert_raise ArgumentError, "Activity #{invalid.id} has no space ID", &Backfill.run/0

    assert Repo.reload!(valid).access_context_id == ctx.company_context.id
    assert Repo.reload!(invalid).access_context_id == ctx.company_context.id
  end

  defp insert_hub_activity(ctx, hub, folder, space_id) do
    insert_activity(ctx, "resource_hub_folder_created", %{
      space_id: space_id,
      resource_hub_id: hub.id,
      folder_id: folder.id,
      node_id: folder.node_id,
      resource_name: folder.name
    })
  end

  defp insert_activity(ctx, action, content) do
    Repo.insert!(%Activity{
      action: action,
      author_id: ctx.creator.id,
      access_context_id: ctx.company_context.id,
      content: Map.put(content, :company_id, ctx.company.id),
      updated_at: ~N[2025-01-01 00:00:00]
    })
  end
end
