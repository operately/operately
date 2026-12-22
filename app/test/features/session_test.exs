defmodule Operately.Features.SessionTest do
  use Operately.FeatureCase
  alias Operately.Support.Features.SessionTestSteps, as: Steps

  set_app_config(:allow_signup_with_email, true)
  set_app_config(:allow_login_with_email, true)
  set_app_config(:allow_login_with_google, true)
  set_app_config(:allow_signup_with_google, true)

  @account_info %{
    email: "hello@localhost.test",
    password: "Aa12345#&!123"
  }

  setup ctx, do: Factory.setup(ctx)

  feature "successful login", ctx do
    ctx
    |> Steps.given_i_have_an_account(@account_info)
    |> Steps.open_operately()
    |> Steps.assert_on_the_login_page()
    |> Steps.fill_out_login_form(@account_info)
    |> Steps.submit_login_form()
    |> Steps.assert_on_the_company_home_page()
  end

  feature "login with incorrect email", ctx do
    ctx
    |> Steps.given_i_have_an_account(@account_info)
    |> Steps.open_operately()
    |> Steps.assert_on_the_login_page()
    |> Steps.fill_out_login_form(%{email: "non-existing@email.com", password: @account_info[:password]})
    |> Steps.submit_login_form()
    |> Steps.assert_invalid_email_error()
  end

  feature "attemp login with incorrect password", ctx do
    ctx
    |> Steps.given_i_have_an_account(@account_info)
    |> Steps.open_operately()
    |> Steps.assert_on_the_login_page()
    |> Steps.fill_out_login_form(%{email: @account_info[:email], password: "incorrect-password"})
    |> Steps.submit_login_form()
    |> Steps.assert_wrong_password_error()
  end

  feature "redirect after login to the page I was trying to access", ctx do
    ctx
    |> Steps.given_i_have_an_account(@account_info)
    |> Steps.visit_a_protected_page()
    |> Steps.assert_i_am_redirected_to_login_page()
    |> Steps.fill_out_login_form(@account_info)
    |> Steps.submit_login_form()
    |> Steps.assert_on_the_protected_page()
  end

  feature "a password reset link without a token leads to a new request", ctx do
    ctx
    |> Steps.open_password_reset_without_token()
    |> Steps.assert_on_forgot_password_page()
  end

  feature "forgot password", ctx do
    ctx
    |> Steps.given_i_have_an_account(@account_info)
    |> Steps.open_operately()
    |> Steps.assert_on_the_login_page()
    |> Steps.click_forgot_password_link()
    |> Steps.fill_out_forgot_password_form_and_submit(@account_info)
    |> Steps.open_password_reset_link_from_email()
    |> Steps.fill_out_reset_password_form(@account_info)
    |> Steps.assert_password_changed(@account_info)
  end

end
