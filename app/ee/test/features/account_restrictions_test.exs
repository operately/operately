defmodule Operately.EE.Features.AccountRestrictionsTest do
  use Operately.FeatureCase

  feature "a site admin reviews a flag, suspends an account and restores it", ctx do
    ctx = ctx |> Factory.add_account(:account) |> Factory.add_account(:admin)
    {:ok, admin} = Operately.People.Account.promote_to_admin(ctx.admin)
    {:ok, flag} = Operately.AccountRestrictions.record(ctx.account, :admin_denied, Ecto.UUID.generate(), 3)
    Wallaby.Browser.resize_window(ctx.session, 1350, 920)

    ctx
    |> UI.visit("/accounts/auth/test_login?id=#{admin.id}")
    |> UI.visit("/admin?tab=accounts")
    |> UI.click(testid: "account-actions-#{ctx.account.id}")
    |> UI.click(testid: "account-access-#{ctx.account.id}")
    |> UI.assert_has(testid: "confirm-#{flag.incident_id}")
    |> UI.click(testid: "suspend-account")
    |> UI.assert_has(css: "[data-test-id='submit-review']:disabled")
    |> submit_review("Investigating unexpected admin requests")
    |> UI.assert_has(testid: "restore-account")
    |> UI.click(testid: "dismiss-#{flag.incident_id}")
    |> submit_review("Verified with the account owner")
    |> UI.refute_has(testid: "dismiss-#{flag.incident_id}")
    |> UI.click(testid: "restore-account")
    |> submit_review("Investigation complete")
    |> UI.assert_has(testid: "account-status-none")
    |> UI.refute_has(testid: "restore-account")
  end

  defp submit_review(ctx, reason) do
    ctx
    |> UI.fill(testid: "review-reason-input", with: reason)
    |> UI.click(testid: "submit-review")
  end
end
