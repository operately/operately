defmodule OperatelyWeb.AccountSessionControllerTest do
  use OperatelyWeb.ConnCase

  import Operately.PeopleFixtures
  import Operately.CompaniesFixtures

  setup do
    company_fixture()
    %{account: account_fixture()}
  end

  describe "POST /accounts/log_in" do
    setup do
      previous = Application.fetch_env!(:operately, :allow_login_with_email)
      on_exit(fn -> Application.put_env(:operately, :allow_login_with_email, previous) end)
    end

    test "rejects valid credentials when email login is disabled", %{conn: conn, account: account} do
      Application.put_env(:operately, :allow_login_with_email, false)

      conn = post(conn, "/accounts/log_in", %{email: account.email, password: valid_account_password()})

      assert conn.status == 401
      refute get_session(conn, :account_token)
      refute conn.resp_cookies["_operately_web_account_remember_me"]
    end

    test "starts a session when email login is enabled", %{conn: conn, account: account} do
      Application.put_env(:operately, :allow_login_with_email, true)

      conn = post(conn, "/accounts/log_in", %{email: account.email, password: valid_account_password()})

      assert Operately.People.get_account_by_session_token(get_session(conn, :account_token)).id == account.id
    end
  end

  describe "GET /accounts/log_in" do
    test "returns 200 if the account is already logged in", %{conn: conn, account: account} do
      conn = conn |> log_in_account(account) |> get("/accounts/log_in")
      assert html_response(conn, 200)
    end
  end

  describe "DELETE /accounts/log_out" do
    test "logs the account out", %{conn: conn, account: account} do
      conn = conn |> log_in_account(account) |> delete("/accounts/log_out")
      refute get_session(conn, :account_token)
      assert conn.status == 200
    end

    test "succeeds even if the account is not logged in", %{conn: conn} do
      conn = delete(conn, "/accounts/log_out")
      refute get_session(conn, :account_token)
      assert conn.status == 200
    end
  end
end
