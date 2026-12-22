defmodule OperatelyWeb.AccountAuthTest do
  use OperatelyWeb.ConnCase, async: true

  alias Operately.People
  alias Operately.Companies.ShortId
  alias Operately.Support.Factory
  alias OperatelyWeb.AccountAuth
  import Operately.PeopleFixtures

  @remember_me_cookie "_operately_web_account_remember_me"

  setup %{conn: conn} do
    conn =
      conn
      |> Map.replace!(:secret_key_base, OperatelyWeb.Endpoint.config(:secret_key_base))
      |> init_test_session(%{})

    %{account: account_fixture(), conn: conn}
  end

  describe "log_in_account/3" do
    test "first login revokes outstanding personal provisioning invitations", %{conn: conn} do
      invites = Operately.InviteLinksFixtures.personal_invites_across_companies_fixture()
      conn = AccountAuth.log_in_account(conn, invites.account)
      assert get_session(conn, :account_token)
      refute Operately.Repo.reload!(invites.invitation_a).is_active
      refute Operately.Repo.reload!(invites.invitation_b).is_active
      assert Operately.Repo.reload!(invites.account).hashed_password == invites.account.hashed_password
    end

    test "rejects browser and desktop sessions for a deleted account", %{conn: conn, account: account} do
      Operately.Repo.soft_delete!(account)
      session_count = Operately.Repo.aggregate(People.AccountToken, :count)
      assert %{status: 403, halted: true} = AccountAuth.log_in_account(conn, account)
      assert %{status: 403, halted: true} = AccountAuth.log_in_desktop_account(build_conn() |> init_test_session(%{}), account)
      assert Operately.Repo.aggregate(People.AccountToken, :count) == session_count
    end

    test "preserves internal template return paths", %{conn: conn, account: account} do
      path = "/templates/example/use"
      conn = AccountAuth.log_in_account(conn, account, %{"redirect_to" => path})
      assert redirected_to(conn) == path
    end

    test "preserves encoded query values in internal return paths", %{conn: conn, account: account} do
      path = "/templates/example/use?source=%2Fcatalog#form"
      conn = AccountAuth.log_in_account(conn, account, %{"redirect_to" => path})
      assert redirected_to(conn) == path
    end

    test "rejects unsafe return paths through Phoenix", %{conn: conn, account: account} do
      for path <- ["https://evil.test", "//evil.test", "/\\evil.test", "/\nevil.test", "/\t/evil.test"] do
        assert_raise ArgumentError, fn ->
          AccountAuth.log_in_account(conn, account, %{"redirect_to" => path})
        end
      end
    end

    test "rejects unsafe session return paths through Phoenix", %{conn: conn, account: account} do
      for key <- [:redirect_to, :account_return_to] do
        assert_raise ArgumentError, fn ->
          conn |> put_session(key, "//evil.test") |> AccountAuth.log_in_account(account)
        end
      end
    end

    test "stores the account token in the session", %{conn: conn, account: account} do
      conn = AccountAuth.log_in_account(conn, account)
      assert token = get_session(conn, :account_token)
      assert get_session(conn, :live_socket_id) == "accounts_sessions:#{Base.url_encode64(token)}"
      assert People.get_account_by_session_token(token)
    end

    test "clears everything previously stored in the session", %{conn: conn, account: account} do
      conn = conn |> put_session(:to_be_removed, "value") |> AccountAuth.log_in_account(account)
      refute get_session(conn, :to_be_removed)
    end

    test "writes a cookie if remember_me is configured", %{conn: conn, account: account} do
      conn = conn |> fetch_cookies() |> AccountAuth.log_in_account(account, %{"remember_me" => "true"})
      assert get_session(conn, :account_token) == conn.cookies[@remember_me_cookie]

      assert %{value: signed_token, max_age: max_age} = conn.resp_cookies[@remember_me_cookie]
      assert signed_token != get_session(conn, :account_token)
      assert max_age == 5_184_000
    end
  end

  defp change_password(conn, account) do
    conn = assign(conn, :current_account, account)

    OperatelyWeb.Api.Mutations.ChangePassword.call(conn, %{
      current_password: valid_account_password(),
      new_password: "new-password-123",
      new_password_confirmation: "new-password-123"
    })
  end

  describe "renew_session_on_password_change/2" do
    test "clears previous session data when renewing after a password change", %{conn: conn, account: account} do
      old_token = People.generate_account_session_token(account)

      conn =
        conn
        |> put_session(:account_token, old_token)
        |> put_session(:to_be_removed, "value")
        |> AccountAuth.renew_session_on_password_change(account)

      conn = send_resp(conn, 200, "{}")
      refute get_session(conn, :to_be_removed)
      refute Map.has_key?(conn.resp_cookies, "_operately_desktop")
      refute Map.has_key?(conn.resp_cookies, "_operately_desktop_device")
    end

    test "renews desktop cookies with the remembered session and keeps the device identity", %{conn: conn, account: account} do
      desktop = AccountAuth.log_in_desktop_account(conn, account)
      device_hash = :crypto.hash(:sha256, desktop.cookies["_operately_desktop_device"])

      request =
        desktop.resp_cookies
        |> Enum.reduce(conn, fn {name, cookie}, conn -> put_req_cookie(conn, name, cookie.value) end)
        |> AccountAuth.renew_session_on_password_change(account)

      assert {:ok, %{}} = change_password(request, account)
      response = send_resp(request, 200, "{}")
      assert %{max_age: max_age} = response.resp_cookies[@remember_me_cookie]
      assert %{value: "1", max_age: ^max_age} = response.resp_cookies["_operately_desktop"]
      assert %{value: signed_device, max_age: ^max_age} = response.resp_cookies["_operately_desktop_device"]

      assert AccountAuth.desktop_device_hash(put_req_cookie(conn, "_operately_desktop_device", signed_device)) == device_hash
      assert {_, token} = People.DesktopSessions.lookup(device_hash, account.id)
      assert token == get_session(response, :account_token)
    end

    test "keeps an older desktop installation signed in as a saved account after a password change", %{conn: conn, account: account} do
      request = conn |> put_req_cookie("_operately_desktop", "1") |> AccountAuth.renew_session_on_password_change(account)
      assert {:ok, %{}} = change_password(request, account)
      response = send_resp(request, 200, "{}")

      assert %{value: "1", max_age: 5_184_000} = response.resp_cookies["_operately_desktop"]
      device = response.resp_cookies["_operately_desktop_device"].value
      hash = AccountAuth.desktop_device_hash(put_req_cookie(conn, "_operately_desktop_device", device))
      assert {_, token} = People.DesktopSessions.lookup(hash, account.id)
      assert token == get_session(response, :account_token)
    end

    test "a delayed response cannot recreate a session revoked by a later password change", %{conn: conn, account: account} do
      conn = AccountAuth.renew_session_on_password_change(conn, account)
      assert {:ok, %{}} = change_password(conn, account)

      updated_account = People.get_account!(account.id)
      assert {:ok, _} = People.update_account_password(updated_account, "new-password-123", %{password: "later-password-123"})
      tokens_before_response = Operately.Repo.all(People.AccountToken)

      conn = send_resp(conn, 200, "{}")

      assert Operately.Repo.all(People.AccountToken) == tokens_before_response
      refute People.get_account_by_session_token(get_session(conn, :account_token))
    end

    test "does not enable remember me from another account's signed cookie", %{conn: conn, account: account} do
      other_account = account_fixture()
      remembered = AccountAuth.log_in_account(conn, other_account, %{"remember_me" => "true"})
      signed_token = remembered.resp_cookies[@remember_me_cookie].value

      conn =
        conn
        |> put_session(:account_token, People.generate_account_session_token(account))
        |> put_req_cookie(@remember_me_cookie, signed_token)
        |> AccountAuth.renew_session_on_password_change(account)

      conn = send_resp(conn, 200, "{}")

      refute Map.has_key?(conn.resp_cookies, @remember_me_cookie)
    end

    test "does not enable remember me from an unsigned cookie", %{conn: conn, account: account} do
      token = People.generate_account_session_token(account)

      conn =
        conn
        |> put_session(:account_token, token)
        |> put_req_cookie(@remember_me_cookie, token)
        |> AccountAuth.renew_session_on_password_change(account)

      conn = send_resp(conn, 200, "{}")

      refute Map.has_key?(conn.resp_cookies, @remember_me_cookie)
    end
  end

  describe "logout_account/1" do
    test "erases session and cookies", %{conn: conn, account: account} do
      account_token = People.generate_account_session_token(account)

      conn =
        conn
        |> put_session(:account_token, account_token)
        |> put_req_cookie(@remember_me_cookie, account_token)
        |> fetch_cookies()
        |> AccountAuth.log_out_account()

      refute get_session(conn, :account_token)
      refute conn.cookies[@remember_me_cookie]
      assert %{max_age: 0} = conn.resp_cookies[@remember_me_cookie]
      refute People.get_account_by_session_token(account_token)
      assert conn.status == 200
    end

    test "works even if account is already logged out", %{conn: conn} do
      conn = conn |> fetch_cookies() |> AccountAuth.log_out_account()
      refute get_session(conn, :account_token)
      assert %{max_age: 0} = conn.resp_cookies[@remember_me_cookie]
      assert conn.status == 200
    end
  end

  describe "fetch_current_account/2" do
    test "authenticates account from session", %{conn: conn, account: account} do
      account_token = People.generate_account_session_token(account)
      conn = conn |> put_session(:account_token, account_token) |> AccountAuth.fetch_current_account([])
      assert conn.assigns.current_account.id == account.id
    end

    test "authenticates account from cookies", %{conn: conn, account: account} do
      logged_in_conn =
        conn |> fetch_cookies() |> AccountAuth.log_in_account(account, %{"remember_me" => "true"})

      account_token = logged_in_conn.cookies[@remember_me_cookie]
      %{value: signed_token} = logged_in_conn.resp_cookies[@remember_me_cookie]

      conn =
        conn
        |> put_req_cookie(@remember_me_cookie, signed_token)
        |> AccountAuth.fetch_current_account([])

      assert conn.assigns.current_account.id == account.id
      assert get_session(conn, :account_token) == account_token

      assert get_session(conn, :live_socket_id) ==
               "accounts_sessions:#{Base.url_encode64(account_token)}"
    end

    test "does not authenticate if data is missing", %{conn: conn, account: account} do
      _ = People.generate_account_session_token(account)
      conn = AccountAuth.fetch_current_account(conn, [])
      refute get_session(conn, :account_token)
      refute conn.assigns.current_account
    end
  end

  describe "fetch_current_company/2" do
    test "assigns the company and its billing access state", ctx do
      ctx = Factory.add_company(ctx, :company, ctx.account)

      conn =
        ctx.conn
        |> put_req_header("x-company-id", OperatelyWeb.Paths.company_id(ctx.company))
        |> AccountAuth.fetch_current_company([])

      refute conn.halted
      assert conn.assigns.current_company.id == ctx.company.id
      assert conn.assigns.current_company.billing_access_state == :normal
      refute conn.assigns.current_company.billing_read_only
    end

    test "returns 404 and halts for a nonexistent company", %{conn: conn} do
      company_id = ShortId.generate() |> ShortId.encode!()

      conn =
        conn
        |> put_req_header("x-company-id", company_id)
        |> AccountAuth.fetch_current_company([])

      assert conn.halted
      assert conn.status == 404
      refute conn.assigns[:current_company]
    end

    test "leaves the company unassigned when the header is absent", %{conn: conn} do
      conn = AccountAuth.fetch_current_company(conn, [])

      refute conn.halted
      refute conn.assigns[:current_company]
    end

    test "returns 404 and halts when the ID is invalid", %{conn: conn} do
      conn =
        conn
        |> put_req_header("x-company-id", "invalid")
        |> AccountAuth.fetch_current_company([])

      assert conn.halted
      assert conn.status == 404
      refute conn.assigns[:current_company]
    end
  end

  describe "redirect_if_account_is_authenticated/2" do
    test "redirects if account is authenticated", %{conn: conn, account: account} do
      conn = conn |> assign(:current_account, account) |> AccountAuth.redirect_if_account_is_authenticated([])
      assert conn.halted
      assert redirected_to(conn) == "/"
    end

    test "does not redirect if account is not authenticated", %{conn: conn} do
      conn = AccountAuth.redirect_if_account_is_authenticated(conn, [])
      refute conn.halted
      refute conn.status
    end
  end

  describe "require_authenticated_account/2" do
    test "redirects if account is not authenticated", %{conn: conn} do
      conn = conn |> fetch_flash() |> AccountAuth.require_authenticated_account([])
      assert conn.halted

      assert conn.status == 302
    end

    test "stores the path to redirect to on GET", %{conn: conn} do
      halted_conn =
        %{conn | path_info: ["foo"], query_string: ""}
        |> fetch_flash()
        |> AccountAuth.require_authenticated_account([])

      assert halted_conn.halted
      assert get_session(halted_conn, :account_return_to) == "/foo"

      halted_conn =
        %{conn | path_info: ["foo"], query_string: "bar=baz"}
        |> fetch_flash()
        |> AccountAuth.require_authenticated_account([])

      assert halted_conn.halted
      assert get_session(halted_conn, :account_return_to) == "/foo?bar=baz"

      halted_conn =
        %{conn | path_info: ["foo"], query_string: "bar", method: "POST"}
        |> fetch_flash()
        |> AccountAuth.require_authenticated_account([])

      assert halted_conn.halted
      refute get_session(halted_conn, :account_return_to)
    end

    test "does not redirect if account is authenticated", %{conn: conn, account: account} do
      conn = conn |> assign(:current_account, account) |> AccountAuth.require_authenticated_account([])
      refute conn.halted
      refute conn.status
    end
  end
end
