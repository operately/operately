defmodule OperatelyEE.AdminApi.Mutations.UpdateSecurityAlertSettingsTest do
  use OperatelyWeb.TurboCase

  alias Operately.SystemSettings

  test "only site admins can change security alerts", ctx do
    user = ctx |> Factory.add_account(:account) |> Factory.log_in_account(:account)
    assert {401, _} = admin_mutation(user.conn, :update_security_alert_settings, %{enabled: true, recipients: ["alerts@example.org"]})
    refute SystemSettings.get()
  end

  test "saves unique addresses and rejects invalid updates without losing the current recipients", ctx do
    ctx = Factory.add_account(ctx, :account)
    {:ok, _} = Operately.People.Account.promote_to_admin(ctx.account)
    admin = ctx |> Factory.reload(:account) |> Factory.log_in_account(:account)

    inputs = %{enabled: true, recipients: [" Alerts@example.org ", "alerts@example.org"]}
    assert {200, %{enabled: true, recipients: ["alerts@example.org"]}} = admin_mutation(admin.conn, :update_security_alert_settings, inputs)

    for invalid <- [[], ["bad-address", "alerts@example.org"]] do
      assert {400, _} = admin_mutation(admin.conn, :update_security_alert_settings, %{inputs | recipients: invalid})
    end

    assert SystemSettings.security_alert_recipients() == ["alerts@example.org"]
    assert {200, %{enabled: false, recipients: ["alerts@example.org"]}} = admin_mutation(admin.conn, :update_security_alert_settings, %{inputs | enabled: false})
    assert SystemSettings.security_alert_recipients() == []
    assert SystemSettings.get().security_alert_recipients == ["alerts@example.org"]
  end
end
