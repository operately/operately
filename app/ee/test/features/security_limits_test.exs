defmodule Operately.EE.Features.SecurityLimitsTest do
  use Operately.FeatureCase

  feature "a site admin saves limits and reviews defaults before applying them", ctx do
    Operately.Support.SecurityLimits.preserve_snapshot()
    ctx = Factory.add_account(ctx, :admin)
    {:ok, admin} = Operately.People.Account.promote_to_admin(ctx.admin)
    Wallaby.Browser.resize_window(ctx.session, 1200, 1520)

    ctx
    |> UI.visit("/accounts/auth/test_login?id=#{admin.id}")
    |> UI.visit("/admin/security")
    |> UI.assert_has(css: "[data-test-id='restore-security-limits']:disabled")
    |> UI.fill(testid: "alert-recipients", with: "draft@example.org")
    |> UI.fill(testid: "limit-requestsPerAccount", with: "59")
    |> UI.assert_has(css: "[data-test-id='limit-requestsPerAccount'][aria-invalid='true']")
    |> UI.assert_has(css: "[data-test-id='save-security-limits']:disabled")
    |> UI.fill(testid: "limit-requestsPerAccount", with: "160")
    |> UI.click(testid: "save-security-limits")
    |> UI.assert_has(testid: "security-limits-saved")
    |> UI.assert_has(testid: "alert-recipients", value: "draft@example.org")
    |> UI.visit("/admin/security")
    |> UI.assert_has(testid: "limit-requestsPerAccount", value: "160")
    |> UI.click(testid: "restore-security-limits")
    |> UI.assert_has(testid: "limit-requestsPerAccount", value: "300")

    assert Operately.SecurityLimits.account_requests().limit == 160

    ctx
    |> UI.click(testid: "save-security-limits")
    |> UI.assert_has(testid: "security-limits-saved")

    assert Operately.SecurityLimits.account_requests().limit == 300
  end
end
