defmodule OperatelyEE.AdminApi.Queries.GetAccountRestrictionsTest do
  use OperatelyWeb.TurboCase

  alias Operately.AccountRestrictions
  alias Operately.People.Account
  alias Operately.Support.QueryCounter
  alias OperatelyEE.AdminApi.Queries.GetAccountRestrictions

  test "incident history is private to site administrators", ctx do
    ctx = ctx |> Factory.setup() |> Factory.log_in_account(:account)
    assert {401, _} = admin_query(ctx.conn, :get_account_restrictions, %{account_id: ctx.account.id})
  end

  test "reads current access and history in one snapshot even before the first incident", ctx do
    ctx = Factory.setup(ctx)

    {result, reads} =
      QueryCounter.count_selects(["account_restriction_incidents"], fn ->
        GetAccountRestrictions.call(ctx.conn, %{account_id: ctx.account.id})
      end)

    assert {:ok, %{current_incident_id: nil, incidents: [], version: 0}} = result
    assert reads == %{"account_restriction_incidents" => 1}
  end

  test "returns the current incident and a chronological audit trail for each incident", ctx do
    ctx = ctx |> Factory.setup() |> Factory.add_account(:target)
    {:ok, admin} = Account.promote_to_admin(ctx.account)
    ctx = ctx |> Factory.reload(:account) |> Factory.log_in_account(:account)
    {:ok, signal} = AccountRestrictions.record(ctx.target, :high_volume, Ecto.UUID.generate(), 301)
    {:ok, _} = AccountRestrictions.review(ctx.target, {:dismiss, signal.incident_id}, admin, "Expected traffic")
    {:ok, manual} = AccountRestrictions.review(ctx.target, :suspend, admin, "Review requested")

    assert {200, result} = admin_query(ctx.conn, :get_account_restrictions, %{account_id: ctx.target.id})
    assert result.version == 3
    assert result.current_incident_id == manual.incident_id
    assert [suspension, dismissed] = result.incidents
    assert suspension.__typename == "restriction_incident"
    assert suspension.id == result.current_incident_id
    assert suspension.manual
    assert suspension.action == "pending_review"
    assert [%{actor_email: email, reason: "Review requested", kind: "suspend"}] = suspension.events
    assert email == admin.email
    refute dismissed.manual
    assert dismissed.status == "dismissed"
    assert [%{kind: "high_volume", count: 301, action: "throttled"} = event, %{kind: "dismiss", action: "none"}] = dismissed.events
    assert event.__typename == "restriction_event"
    assert is_nil(event.actor_email)
    assert event.occurred_at
    assert event.expires_at
  end
end
