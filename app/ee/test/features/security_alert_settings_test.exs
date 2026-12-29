defmodule Operately.EE.Features.SecurityAlertSettingsTest do
  use Operately.FeatureCase

  feature "a site admin configures security alerts", ctx do
    ctx = Factory.add_account(ctx, :admin)
    {:ok, admin} = Operately.People.Account.promote_to_admin(ctx.admin)
    Wallaby.Browser.resize_window(ctx.session, 1260, 1450)

    ctx
    |> UI.visit("/accounts/auth/test_login?id=#{admin.id}")
    |> UI.visit("/admin/email-settings")
    |> UI.assert_has(testid: "notificationemail")
    |> UI.refute_has(testid: "alert-recipients")
    |> UI.visit("/admin")
    |> UI.click(testid: "options-button")
    |> UI.click(testid: "security-settings")
    |> UI.assert_has(css: "[data-test-id='send-test-alert']:disabled")
    |> UI.fill(testid: "alert-recipients", with: "Team@example.org, team@example.org, admin@example.org")
    |> UI.click(testid: "save-security-alerts")
    |> UI.assert_has(testid: "alert-recipients", value: "team@example.org, admin@example.org")
    |> UI.click(testid: "send-test-alert")
    |> UI.assert_has(testid: "test-alert-queued")
    |> UI.click(testid: "security-alerts-enabled")
    |> UI.click(testid: "save-security-alerts")
    |> UI.assert_has(css: "[data-test-id='send-test-alert']:enabled")
    |> UI.visit("/admin/security")
    |> UI.assert_has(css: "[data-test-id='security-alerts-enabled'][data-state='checked']")
    |> UI.assert_has(testid: "alert-recipients", value: "team@example.org, admin@example.org")
  end
end
