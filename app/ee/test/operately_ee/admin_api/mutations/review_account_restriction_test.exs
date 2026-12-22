defmodule OperatelyEE.AdminApi.Mutations.ReviewAccountRestrictionTest do
  use OperatelyWeb.TurboCase

  alias Operately.AccountRestrictions
  alias Operately.People.Account

  setup ctx do
    ctx = ctx |> Factory.setup() |> Factory.add_account(:target)
    {:ok, _} = Account.promote_to_admin(ctx.account)
    ctx |> Factory.reload(:account) |> Factory.log_in_account(:account)
  end

  test "only site admins can review other accounts and a reason is required", ctx do
    user = Factory.log_in_account(ctx, :target)
    assert {401, _} = review(user, "suspend", 0)
    assert {403, _} = review(ctx, "suspend", 0, %{account_id: ctx.account.id})
    assert {400, _} = review(ctx, "suspend", 0, %{reason: "  "})
    assert {404, _} = review(ctx, "dismiss", 0, %{incident_id: "bad-id"})
    refute AccountRestrictions.current(ctx.target)
  end

  test "dismissal preserves an independent suspension and a stale restore cannot release it", ctx do
    {:ok, signal} = AccountRestrictions.record(ctx.target, :distinct_failures, Ecto.UUID.generate(), 50)
    assert {200, _} = review(ctx, "suspend", 1)
    assert {400, _} = review(ctx, "restore", 1)
    assert {200, _} = review(ctx, "dismiss", 2, %{incident_id: signal.incident_id})
    assert %{action: :pending_review} = AccountRestrictions.current(ctx.target)
    assert {200, _} = review(ctx, "restore", 3)
    refute AccountRestrictions.current(ctx.target)
  end

  test "a ban requires two different confirmed incidents and an up-to-date review", ctx do
    past = DateTime.add(DateTime.utc_now(), -3601, :second)
    {:ok, first} = AccountRestrictions.record(ctx.target, :admin_denied, Ecto.UUID.generate(), 3, now: past)
    {:ok, second} = AccountRestrictions.record(ctx.target, :admin_denied, Ecto.UUID.generate(), 3)
    assert {200, _} = review(ctx, "confirm", 2, %{incident_id: first.incident_id})
    assert {400, _} = review(ctx, "confirm", 3, %{incident_id: first.incident_id})
    assert {400, _} = review(ctx, "confirm", 2, %{incident_id: second.incident_id})
    refute AccountRestrictions.current(ctx.target)
    assert {200, _} = review(ctx, "confirm", 3, %{incident_id: second.incident_id})
    assert %{action: :banned} = AccountRestrictions.current(ctx.target)
  end

  defp review(ctx, action, version, extra \\ %{}) do
    inputs = %{account_id: ctx.target.id, action: action, version: version, reason: "Reviewed logs"}
    admin_mutation(ctx.conn, :review_account_restriction, Map.merge(inputs, extra))
  end
end
