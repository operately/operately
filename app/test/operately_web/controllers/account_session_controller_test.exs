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

    test "web and CLI sign-in return the remaining restriction time", %{account: account} do
      Application.put_env(:operately, :allow_login_with_email, true)
      {:ok, _} = Operately.AccountRestrictions.record(account, :distinct_failures, Ecto.UUID.generate(), 50)

      for path <- ["/accounts/log_in", "/api/v2/cli_auth/auth_password"] do
        conn = post(build_conn(), path, %{email: account.email, password: valid_account_password()})
        assert conn.status == 429
        assert [retry_after] = get_resp_header(conn, "retry-after")
        assert String.to_integer(retry_after) in 1..3600
      end
    end

    test "suspended accounts must sign in again after restoration", %{conn: conn, account: account} do
      Application.put_env(:operately, :allow_login_with_email, true)
      {:ok, _} = Operately.AccountRestrictions.record(account, :internal_network_blocked, Ecto.UUID.generate(), 2)
      conn = post(conn, "/accounts/log_in", %{email: account.email, password: valid_account_password()})
      assert conn.status == 403
      refute get_session(conn, :account_token)

      {:ok, admin} = Operately.People.Account.promote_to_admin(account_fixture())
      snapshot = Operately.AccountRestrictions.restore_snapshot(account)
      {:ok, _} = Operately.AccountRestrictions.review(account, {:restore, snapshot}, admin, "Resolved")
      fresh = post(build_conn(), "/accounts/log_in", %{email: account.email, password: valid_account_password()})
      assert Operately.People.get_account_by_session_token(get_session(fresh, :account_token)).id == account.id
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
