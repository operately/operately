defmodule OperatelyEE.AdminApi.Queries.GetSecurityAlertSettingsTest do
  use OperatelyWeb.TurboCase

  test "only site admins can read the saved recipients, including when alerts are off", ctx do
    ctx = Factory.add_account(ctx, :account)
    user = Factory.log_in_account(ctx, :account)
    assert {401, _} = admin_query(user.conn, :get_security_alert_settings, %{})

    {:ok, _} = Operately.People.Account.promote_to_admin(ctx.account)
    admin = ctx |> Factory.reload(:account) |> Factory.log_in_account(:account)
    assert {200, %{enabled: false, recipients: []}} = admin_query(admin.conn, :get_security_alert_settings, %{})

    {:ok, _} = Operately.SystemSettings.upsert(%{security_alert_recipients: ["alerts@example.org"]})
    assert {200, %{enabled: false, recipients: ["alerts@example.org"]}} = admin_query(admin.conn, :get_security_alert_settings, %{})
  end
end
