defmodule OperatelyWeb.Api.Mutations.ChangePasswordTest do
  use OperatelyWeb.TurboCase

  alias Operately.People
  alias Phoenix.ConnTest

  @remember_me_cookie "_operately_web_account_remember_me"
  @current_password "Aa12345#&!123"
  @new_password "new-password-123"

  setup ctx do
    Factory.setup(ctx)
    |> Factory.add_company_member(:member, email: "hello@local.test", password: @current_password)
  end

  test "a throttled password change keeps the session and returns the retry time", ctx do
    account = People.get_account!(ctx.member.account_id)
    browser = browser_session(account, false)
    {:ok, _} = Operately.AccountRestrictions.record(account, :high_volume, Ecto.UUID.generate(), 301)

    response = change_password(ConnTest.recycle(browser), password_inputs())

    assert response.status == 429
    assert [seconds] = Plug.Conn.get_resp_header(response, "retry-after")
    assert String.to_integer(seconds) in 1..300
    assert People.get_account_by_session_token(get_session(browser, :account_token))
  end

  test "revokes old credentials and renews the requesting browser", ctx do
    credentials = create_credentials(ctx, false)
    %{account: account, browser: browser, other_browser: other_browser, reset_token: reset_token} = credentials
    old_tokens = Enum.map([browser, other_browser], &get_session(&1, :account_token))
    other_account = People.get_account!(ctx.creator.account_id)
    unaffected_token = People.generate_account_session_token(other_account)

    for previous_browser <- [browser, other_browser] do
      assert {200, _} = query(ConnTest.recycle(previous_browser), "people/get_account", %{})
    end

    assert People.get_account_by_reset_password_token(reset_token).id == account.id
    assert People.get_account_by_session_token(unaffected_token).id == other_account.id

    response = change_password(ConnTest.recycle(browser), password_inputs())
    assert response.status == 200
    assert Jason.decode!(response.resp_body) == %{}

    for token <- old_tokens do
      refute People.get_account_by_session_token(token)
    end

    for previous_browser <- [browser, other_browser] do
      assert {401, _} = query(ConnTest.recycle(previous_browser), "people/get_account", %{})
    end

    refute People.get_account_by_reset_password_token(reset_token)

    assert {403, _} =
             mutation(ctx.conn, :reset_password, %{
               email: account.email,
               password: "attacker-password-123",
               password_confirmation: "attacker-password-123",
               reset_password_token: reset_token
             })

    assert People.get_account_by_email_and_password(account.email, @new_password)
    refute People.get_account_by_email_and_password(account.email, @current_password)
    refute People.get_account_by_email_and_password(account.email, "attacker-password-123")
    assert People.get_account_by_session_token(unaffected_token).id == other_account.id

    token = get_session(response, :account_token)
    assert is_binary(token)
    refute token in old_tokens
    assert get_session(response, :live_socket_id) == "accounts_sessions:#{Base.url_encode64(token)}"
    assert response.private.plug_session_info == :renew

    # Recycling carries only the HTTP cookies to the next endpoint request.
    next_request = ConnTest.dispatch(ConnTest.recycle(response), OperatelyWeb.Endpoint, :get, "/api/v2/people/get_account", %{})
    assert next_request.status == 200
    assert next_request.assigns.current_account.id == account.id
    assert get_session(next_request, :account_token) == token
    assert get_session(next_request, :live_socket_id) == "accounts_sessions:#{Base.url_encode64(token)}"
    refute Map.has_key?(response.resp_cookies, @remember_me_cookie)
  end

  test "replaces a remembered browser cookie", ctx do
    account = People.get_account!(ctx.member.account_id)
    browser = browser_session(account, true)
    response = change_password(ConnTest.recycle(browser), password_inputs())

    assert %{value: signed_token, max_age: 5_184_000} = response.resp_cookies[@remember_me_cookie]
    assert {200, _} = query(cookie_browser(signed_token), "people/get_account", %{})
    assert {401, _} = query(cookie_browser(browser.resp_cookies[@remember_me_cookie].value), "people/get_account", %{})
  end

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, :change_password, %{})
    end

    test "it fails with empty params", ctx do
      ctx = Factory.log_in_person(ctx, :member)
      assert {403, _} = mutation(ctx.conn, :change_password, %{})
    end

    test "it requires a valid current password and preserves credentials on rejection", ctx do
      %{account: account, browser: browser, other_browser: other_browser, reset_token: reset_token} = create_credentials(ctx, true)
      tokens_before = Repo.all(People.AccountToken) |> Enum.sort_by(& &1.id)

      response = change_password(ConnTest.recycle(browser), %{password_inputs() | current_password: "invalid-password"})
      assert response.status == 403
      assert People.get_account!(account.id).hashed_password == account.hashed_password
      assert People.get_account_by_email_and_password(account.email, @current_password)
      refute People.get_account_by_email_and_password(account.email, @new_password)
      assert Repo.all(People.AccountToken) |> Enum.sort_by(& &1.id) == tokens_before
      assert get_session(response, :account_token) == get_session(browser, :account_token)
      refute Map.has_key?(response.resp_cookies, @remember_me_cookie)
      refute Map.has_key?(response.resp_cookies, "_operately_key")
      assert People.get_account_by_reset_password_token(reset_token).id == account.id

      for previous_browser <- [browser, other_browser] do
        assert {200, _} = query(ConnTest.recycle(previous_browser), "people/get_account", %{})
      end
    end

    test "it rejects an invalid new password", ctx do
      ctx = Factory.log_in_person(ctx, :member)
      assert {403, _} = mutation(ctx.conn, :change_password, %{password_inputs() | new_password: "short", new_password_confirmation: "short"})
    end

    test "it requires a valid password confirmation", ctx do
      ctx = Factory.log_in_person(ctx, :member)
      assert {403, _} = mutation(ctx.conn, :change_password, %{password_inputs() | new_password_confirmation: "invalid-confirmation"})
    end
  end

  defp create_credentials(ctx, remember_me) do
    account = People.get_account!(ctx.member.account_id)
    {reset_token, stored_token} = People.AccountToken.build_email_token(account, "reset_password")
    Repo.insert!(stored_token)

    %{
      account: account,
      reset_token: reset_token,
      browser: browser_session(account, remember_me),
      other_browser: browser_session(account, false)
    }
  end

  defp browser_session(account, remember_me) do
    ConnTest.dispatch(ConnTest.build_conn(), OperatelyWeb.Endpoint, :get, "/accounts/auth/test_login", %{
      id: account.id,
      remember_me: to_string(remember_me)
    })
  end

  defp cookie_browser(signed_token) do
    ConnTest.build_conn() |> ConnTest.put_req_cookie(@remember_me_cookie, signed_token)
  end

  defp change_password(conn, inputs) do
    ConnTest.dispatch(conn, OperatelyWeb.Endpoint, :post, "/api/v2/change_password", inputs)
  end

  defp password_inputs do
    %{current_password: @current_password, new_password: @new_password, new_password_confirmation: @new_password}
  end
end
