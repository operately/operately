defmodule OperatelyEE.AdminApi.Queries.GetSecurityLimitsTest do
  use OperatelyWeb.TurboCase

  test "only site admins can read the current limits and their allowed ranges", ctx do
    ctx = Factory.add_account(ctx, :account)
    user = Factory.log_in_account(ctx, :account)
    assert {401, _} = admin_query(user.conn, :get_security_limits, %{})

    {:ok, _} = Operately.People.Account.promote_to_admin(ctx.account)
    admin = ctx |> Factory.reload(:account) |> Factory.log_in_account(:account)
    Repo.update_all(Operately.SecurityLimits, set: [requests_per_ip: 750], inc: [version: 1])

    assert {200, %{limits: limits}} = admin_query(admin.conn, :get_security_limits, %{})
    assert limits.version == 2
    assert %{value: 750, default: 1_200, minimum: 120, maximum: 100_000} = limits.requests_per_ip
  end
end
