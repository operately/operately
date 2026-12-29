defmodule OperatelyEE.AdminApi.Mutations.UpdateSecurityLimitsTest do
  use OperatelyWeb.TurboCase

  alias Operately.{SecurityLimits, SystemSettings}

  setup ctx do
    ctx = Factory.add_account(ctx, :account)
    inputs = Map.merge(SecurityLimits.defaults(), %{expected_version: SecurityLimits.get!().version, requests_per_account: 150})
    Map.put(ctx, :inputs, inputs)
  end

  test "a regular account cannot change the limits", ctx do
    user = Factory.log_in_account(ctx, :account)
    assert {401, _} = admin_mutation(user.conn, :update_security_limits, ctx.inputs)
    assert SecurityLimits.get!().requests_per_account == 300
  end

  test "only valid, current edits take effect and saving leaves alerts unchanged", ctx do
    Operately.Support.SecurityLimits.preserve_snapshot()
    {:ok, _} = Operately.People.Account.promote_to_admin(ctx.account)
    admin = ctx |> Factory.reload(:account) |> Factory.log_in_account(:account)
    {:ok, _} = SystemSettings.upsert(%{security_alerts_enabled: true, security_alert_recipients: ["alerts@example.org"]})

    assert {400, _} = admin_mutation(admin.conn, :update_security_limits, %{ctx.inputs | admin_denials: 1})
    assert {200, %{limits: saved}} = admin_mutation(admin.conn, :update_security_limits, ctx.inputs)
    assert saved.version == ctx.inputs.expected_version + 1
    assert saved.requests_per_account.value == 150
    assert SecurityLimits.account_requests().limit == 150

    assert {400, _} = admin_mutation(admin.conn, :update_security_limits, %{ctx.inputs | requests_per_account: 200})
    assert SecurityLimits.get!().requests_per_account == 150
    assert SystemSettings.security_alert_settings() == %{enabled: true, recipients: ["alerts@example.org"]}
  end
end
