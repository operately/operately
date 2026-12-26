defmodule Operately.Data.Change113CreateSubscriptionListsForKpisTest do
  use Operately.DataCase

  import Operately.KpisFixtures

  alias Operately.Data.Change113CreateSubscriptionListsForKpis, as: Backfill
  alias Operately.Notifications.{Subscription, SubscriptionList}
  alias Operately.Support.QueryCounter

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_space_member(:champion, :space)
  end

  test "repairs missing and stale list links and preserves existing subscriptions", ctx do
    champion_id = ctx.champion.id
    missing = create_kpi(ctx, "Missing list") |> remove_subscription_list()
    championless = create_kpi(ctx, "No champion", nil) |> remove_subscription_list()

    active = create_kpi(ctx, "Active subscription")
    active_subscription = update_champion_subscription(active, type: :joined)
    active_list_id = active.subscription_list_id

    canceled = create_kpi(ctx, "Canceled subscription")
    canceled_subscription = update_champion_subscription(canceled, type: :mentioned, canceled: true)
    canceled_list_id = canceled.subscription_list_id

    stale = create_kpi(ctx, "Stale link")
    stale_list_id = stale.subscription_list_id
    Repo.delete!(champion_subscription(stale))
    stale |> change(subscription_list_id: active_list_id) |> Repo.update!()

    assert {{:ok, :ok}, %{"kpis" => 1}} = QueryCounter.count_selects(:all, &Backfill.run/0)

    missing_list_id = assert_owned_list(missing)
    championless_list_id = assert_owned_list(championless)
    assert ^active_list_id = assert_owned_list(active)
    assert ^canceled_list_id = assert_owned_list(canceled)
    assert ^stale_list_id = assert_owned_list(stale)

    assert [%Subscription{person_id: ^champion_id, type: :invited, canceled: false}] = subscriptions(missing_list_id)
    assert [] = subscriptions(championless_list_id)
    assert %Subscription{type: :invited, canceled: false} = champion_subscription(stale)
    assert champion_subscription(active) == active_subscription
    assert champion_subscription(canceled) == canceled_subscription

    links = [
      {missing, missing_list_id},
      {championless, championless_list_id},
      {active, active_list_id},
      {canceled, canceled_list_id},
      {stale, stale_list_id}
    ]

    before_rerun = Enum.map(links, fn {_kpi, list_id} -> subscriptions(list_id) end)

    assert {:ok, :ok} = Backfill.run()

    after_rerun =
      Enum.map(links, fn {kpi, list_id} ->
        assert ^list_id = assert_owned_list(kpi)
        subscriptions(list_id)
      end)

    assert after_rerun == before_rerun
  end

  test "uses one SELECT when rerunning with one or many settled KPIs", ctx do
    create_kpi(ctx, "First KPI")
    assert {:ok, :ok} = Backfill.run()
    assert {{:ok, :ok}, one_kpi_selects} = QueryCounter.count_selects(:all, &Backfill.run/0)

    for number <- 2..5, do: create_kpi(ctx, "KPI #{number}")
    assert {:ok, :ok} = Backfill.run()
    assert {{:ok, :ok}, many_kpi_selects} = QueryCounter.count_selects(:all, &Backfill.run/0)

    assert one_kpi_selects == %{"kpis" => 1}
    assert many_kpi_selects == one_kpi_selects
  end

  test "raises when more than one list belongs to a KPI", ctx do
    kpi = create_kpi(ctx, "Duplicate lists")
    Repo.insert!(SubscriptionList.changeset(%{parent_id: kpi.id, parent_type: :kpi}))

    assert_raise RuntimeError, ~r/multiple subscription lists.*#{kpi.id}/i, &Backfill.run/0
  end

  defp create_kpi(ctx, name), do: create_kpi(ctx, name, ctx.champion.id)

  defp create_kpi(ctx, name, champion_id) do
    kpi_fixture(ctx.creator, %{space_id: ctx.space.id, champion_id: champion_id, name: name})
  end

  defp remove_subscription_list(kpi) do
    list_id = kpi.subscription_list_id
    updated_kpi = kpi |> change(subscription_list_id: nil) |> Repo.update!()

    Repo.delete_all(from(s in Subscription, where: s.subscription_list_id == ^list_id))
    Repo.delete!(Repo.get!(SubscriptionList, list_id))

    updated_kpi
  end

  defp update_champion_subscription(kpi, changes) do
    kpi
    |> champion_subscription()
    |> change(changes)
    |> Repo.update!()
  end

  defp champion_subscription(kpi) do
    Repo.get_by!(Subscription, subscription_list_id: kpi.subscription_list_id, person_id: kpi.champion_id)
  end

  defp assert_owned_list(kpi) do
    assert [%SubscriptionList{id: list_id, parent_type: :kpi}] = Repo.all(from(l in SubscriptionList, where: l.parent_id == ^kpi.id))
    assert Repo.reload!(kpi).subscription_list_id == list_id
    list_id
  end

  defp subscriptions(list_id) do
    Repo.all(from(s in Subscription, where: s.subscription_list_id == ^list_id, order_by: s.id))
  end
end
