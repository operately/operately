defmodule OperatelyWeb.CliLoginControllerTest do
  use OperatelyWeb.ConnCase

  alias Operately.People.CliAuthSession
  alias Operately.Repo

  import Operately.CompaniesFixtures

  setup %{conn: conn} do
    for key <- [:allow_login_with_google, :allow_signup_with_google] do
      previous = Application.fetch_env!(:operately, key)
      Application.put_env(:operately, key, true)
      on_exit(fn -> Application.put_env(:operately, key, previous) end)
    end

    conn =
      conn
      |> Map.replace!(:secret_key_base, OperatelyWeb.Endpoint.config(:secret_key_base))
      |> init_test_session(%{})

    company = company_fixture(%{company_name: "CLI Company"})
    creator = company |> Ecto.assoc(:people) |> Operately.Repo.one() |> Operately.Repo.preload(:account)

    %{conn: conn, company: company, creator: creator}
  end

  test "authenticated success pages use the saved language after preference changes", ctx do
    {:ok, _} = Operately.People.update_person(ctx.creator, %{language: "pt-BR"})
    {:ok, session, _} = CliAuthSession.create_pending_google_session()
    ctx.conn |> google_callback(session, ctx.creator.account) |> approve()
    conn = log_in_account(ctx.conn, ctx.creator.account)
    response = get(conn, "/cli-login/#{session.id}/success")
    assert html_response(response, 200) =~ "Autenticação concluída"
    assert response.resp_body =~ ~s(lang="pt-BR")
    Operately.People.update_person(ctx.creator, %{language: "en"})
    response = get(conn, "/cli-login/#{session.id}/success")
    assert html_response(response, 200) =~ "Authentication Complete"
  end

  test "show stores the cli auth session id and redirects into google auth", ctx do
    {:ok, session, _raw_token} = CliAuthSession.create_pending_google_session()

    conn = get(ctx.conn, "/cli-login/#{session.id}")

    assert redirected_to(conn) == "/accounts/auth/google?redirect_to=%2Fcli-login%2F#{session.id}%2Fsuccess"
    assert get_session(conn, :cli_login_request_id) == session.id
  end

  test "opening a second launch link leaves the in-progress Google callback bound to its original CLI", ctx do
    {:ok, first, _} = CliAuthSession.create_pending_google_session()
    {:ok, second, _} = CliAuthSession.create_pending_google_session()
    launch = get(ctx.conn, "/cli-login/#{first.id}")
    started = get(recycle(launch), redirected_to(launch))
    second_launch = get(recycle(started), "/cli-login/#{second.id}")
    assert get_session(second_launch, :oauth_cli_auth_session_id) == first.id
    assert get_session(second_launch, :cli_login_request_id) == second.id
  end

  test "success page does not leak the bootstrap token", ctx do
    {:ok, session, raw_token} = CliAuthSession.create_pending_google_session()
    ctx.conn |> google_callback(session, ctx.creator.account) |> approve()

    conn = get(ctx.conn, "/cli-login/#{session.id}/success")

    assert html_response(conn, 200) =~ "Authentication Complete"
    refute conn.resp_body =~ raw_token
  end

  test "Google sign-in requires a browser decision for this specific CLI session", ctx do
    {:ok, session, raw_token} = CliAuthSession.create_pending_google_session()
    {:ok, other, _} = CliAuthSession.create_pending_google_session()
    conn = google_callback(ctx.conn, session, ctx.creator.account)

    assert Repo.reload!(session).status == :pending
    assert is_nil(Repo.reload!(session).account_id)
    refute get_session(conn, :account_token)
    assert redirected_to(conn) == "/cli-login/#{session.id}/approve"
    page = get(recycle(conn), redirected_to(conn))
    assert html_response(page, 200) =~ ctx.creator.account.email
    refute page.resp_body =~ raw_token

    params = %{decision: "approve", nonce: nonce(page)}
    assert post(ctx.conn, "/cli-login/#{session.id}/approve", params).status == 403
    assert post(recycle(page), "/cli-login/#{other.id}/approve", params).status == 403
    assert Repo.reload!(other).status == :pending
    assert post(recycle(page), "/cli-login/#{session.id}/approve", %{params | nonce: "stale"}).status == 403
    assert Repo.reload!(session).status == :pending

    response = post(recycle(page), "/cli-login/#{session.id}/approve", params)
    assert redirected_to(response) == "/cli-login/#{session.id}/success"
    assert Repo.reload!(session).status == :authenticated
    assert Repo.reload!(session).account_id == ctx.creator.account_id
    refute get_session(response, :account_token)
  end

  test "denied and expired requests cannot be approved from an earlier page", ctx do
    {:ok, session, _} = CliAuthSession.create_pending_google_session()
    conn = google_callback(ctx.conn, session, ctx.creator.account)
    path = "/cli-login/#{session.id}/approve"
    conn = get(recycle(conn), path)
    assert post(recycle(conn), path, %{decision: "deny", nonce: nonce(conn)}).status == 302
    assert Repo.reload!(session).status == :failed
    post(recycle(conn), path, %{decision: "approve", nonce: nonce(conn)})
    assert Repo.reload!(session).status == :failed

    {:ok, session, _} = CliAuthSession.create_pending_google_session()
    conn = google_callback(ctx.conn, session, ctx.creator.account)
    conn = get(recycle(conn), redirected_to(conn))
    session |> Ecto.Changeset.change(expires_at: ~U[2020-01-01 00:00:00Z]) |> Repo.update!()
    post(recycle(conn), "/cli-login/#{session.id}/approve", %{decision: "approve", nonce: nonce(conn)})
    assert Repo.reload!(session).status == :pending
  end

  defp nonce(page) do
    [value] = page.resp_body |> Floki.parse_document!() |> Floki.attribute("input[name=nonce]", "value")
    value
  end

  defp approve(conn) do
    path = redirected_to(conn)
    page = get(recycle(conn), path)
    post(recycle(page), path, %{decision: "approve", nonce: nonce(page)})
  end

  defp google_callback(conn, session, account, invite_token \\ nil) do
    conn
    |> init_test_session(%{oauth_cli_auth_session_id: session.id, oauth_invite_token: invite_token})
    |> assign(:ueberauth_auth, %{info: %{email: account.email, image: "http://example.com/avatar.png", name: account.full_name}})
    |> get("/accounts/auth/google/callback", %{"provider" => "google"})
  end

  test "an account without memberships can approve the CLI to set up a company", ctx do
    account = Operately.PeopleFixtures.account_fixture()
    {:ok, session, _} = CliAuthSession.create_pending_google_session()

    conn = ctx.conn |> google_callback(session, account) |> approve()

    assert Repo.reload!(session).status == :authenticated
    assert Repo.reload!(session).account_id == account.id
    refute get_session(conn, :account_token)
  end

  test "a login request cannot create a new account when Google signup is disabled", ctx do
    Application.put_env(:operately, :allow_signup_with_google, false)
    {:ok, session, _} = CliAuthSession.create_pending_google_session()
    identity = %{email: "new@example.com", full_name: "New Person"}

    conn = google_callback(ctx.conn, session, identity)

    assert redirected_to(conn) == "/cli-login/#{session.id}/success"
    assert Repo.reload!(session).status == :failed
    refute Operately.People.get_account_by_email(identity.email)
  end

  test "a temporary throttle preserves pending Google approvals and returns a retry time", ctx do
    account = ctx.creator.account
    {:ok, session, _} = CliAuthSession.create_pending_google_session()
    pending = google_callback(ctx.conn, session, account)
    {:ok, _} = Operately.AccountRestrictions.record(account, :high_volume, Ecto.UUID.generate(), 301)

    for conn <- [approve(pending), google_callback(build_conn(), session, account), get(build_conn(), "/accounts/auth/test_google", %{account_id: account.id})] do
      assert conn.status == 429
      assert [_] = get_resp_header(conn, "retry-after")
    end

    assert Repo.reload!(session).status == :pending
  end

  test "restoration does not revive a pending Google approval", ctx do
    account = ctx.creator.account
    {:ok, admin} = Operately.People.Account.promote_to_admin(Operately.Support.Factory.add_account(ctx, :admin).admin)
    {:ok, session, _} = CliAuthSession.create_pending_google_session()
    conn = google_callback(ctx.conn, session, account)
    {:ok, _} = Operately.AccountRestrictions.review(account, :suspend, admin, "Review")
    snapshot = Operately.AccountRestrictions.restore_snapshot(account)
    {:ok, _} = Operately.AccountRestrictions.review(account, {:restore, snapshot}, admin, "Resolved")
    approve(conn)
    assert Repo.reload!(session).status == :failed
  end

  test "disabling Google login while approval is pending prevents CLI access", ctx do
    {:ok, session, _} = CliAuthSession.create_pending_google_session()
    conn = google_callback(ctx.conn, session, ctx.creator.account)

    Application.put_env(:operately, :allow_login_with_google, false)
    approve(conn)

    assert Repo.reload!(session).status == :failed
  end

  test "denying Google signup leaves the address available for another attempt", ctx do
    identity = %{email: "retry@example.com", full_name: "Alex"}
    {:ok, first, _} = CliAuthSession.create_pending_google_session(:signup)
    conn = google_callback(ctx.conn, first, identity)
    path = redirected_to(conn)
    page = get(recycle(conn), path)
    post(recycle(page), path, %{decision: "deny", nonce: nonce(page)})
    assert is_nil(Operately.People.get_account_by_email(identity.email))

    {:ok, retry, _} = CliAuthSession.create_pending_google_session(:signup)
    ctx.conn |> google_callback(retry, identity) |> approve()
    assert Repo.reload!(retry).account_id == Operately.People.get_account_by_email(identity.email).id
  end

  test "google signup callback authenticates a newly created account without creating a browser session", ctx do
    email = "new-google-signup@example.com"
    {:ok, session, _raw_token} = CliAuthSession.create_pending_google_session(:signup)

    conn =
      ctx.conn
      |> init_test_session(%{
        oauth_cli_auth_session_id: session.id,
        oauth_redirect_to: "/cli-login/#{session.id}/success"
      })
      |> fetch_flash()
      |> Plug.Conn.assign(:ueberauth_auth, %{
        info: %{
          email: email,
          image: "http://example.com/avatar.png",
          name: "New Google Signup"
        }
      })
      |> get("/accounts/auth/google/callback", %{"provider" => "google"})

    conn = approve(conn)
    updated_session = Repo.get!(CliAuthSession, session.id)
    created_account = Operately.People.get_account_by_email(email)

    assert redirected_to(conn) == "/cli-login/#{session.id}/success"
    assert updated_session.status == :authenticated
    assert updated_session.account_id == created_account.id
    refute get_session(conn, :account_token)
  end

  test "show forwards invite_token to the google auth redirect url", ctx do
    {:ok, session, _raw_token} = CliAuthSession.create_pending_google_session()

    conn = get(ctx.conn, "/cli-login/#{session.id}?invite_token=my-invite-token")

    assert redirected_to(conn) == "/accounts/auth/google?redirect_to=%2Fcli-login%2F#{session.id}%2Fsuccess&invite_token=my-invite-token"
    assert get_session(conn, :cli_login_request_id) == session.id
  end

  test "a rotated invitation ends the pending request instead of leaving the CLI waiting", ctx do
    {:ok, invite} = Operately.InviteLinks.create_invite_link(%{company_id: ctx.company.id, author_id: ctx.creator.id})
    account = Operately.PeopleFixtures.account_fixture()
    {:ok, session, _} = CliAuthSession.create_pending_google_session()
    conn = google_callback(ctx.conn, session, account, invite.token)
    path = redirected_to(conn)
    page = get(recycle(conn), path)
    assert html_response(page, 200) =~ ctx.company.name
    {:ok, _} = Operately.InviteLinks.reset_invite_link_token(invite)

    response = post(recycle(page), path, %{decision: "approve", nonce: nonce(page)})
    assert redirected_to(response) == "/cli-login/#{session.id}/success"
    assert Repo.reload!(session).status == :failed
    assert is_nil(Operately.People.get_person(account, ctx.company))
  end

  test "google callback handles invite before completing cli auth session", ctx do
    {:ok, invite_link} =
      Operately.InviteLinks.create_invite_link(%{
        company_id: ctx.company.id,
        author_id: ctx.creator.id
      })

    lonely_account = Operately.PeopleFixtures.account_fixture()
    {:ok, session, _raw_token} = CliAuthSession.create_pending_google_session()

    conn =
      ctx.conn
      |> init_test_session(%{
        oauth_cli_auth_session_id: session.id,
        oauth_redirect_to: "/cli-login/#{session.id}/success"
      })
      |> fetch_flash()
      |> Plug.Conn.assign(:ueberauth_auth, %{
        info: %{
          email: lonely_account.email,
          image: "http://example.com/avatar.png",
          name: lonely_account.full_name
        }
      })
      |> get("/accounts/auth/google/callback", %{
        "provider" => "google",
        "invite_token" => invite_link.token
      })

    assert is_nil(Operately.People.get_person(lonely_account, ctx.company))
    conn = approve(conn)
    updated_session = Repo.get!(CliAuthSession, session.id)

    assert redirected_to(conn) == "/cli-login/#{session.id}/success"
    assert updated_session.status == :authenticated
    assert updated_session.account_id == lonely_account.id
    refute get_session(conn, :account_token)

    person = Operately.People.get_person(lonely_account, ctx.company)
    assert person != nil
  end

  test "google callback does not replace an existing browser session during cli auth", ctx do
    other_company = company_fixture(%{company_name: "Other Company"})
    other_creator = other_company |> Ecto.assoc(:people) |> Operately.Repo.one() |> Operately.Repo.preload(:account)
    {:ok, session, _raw_token} = CliAuthSession.create_pending_google_session()

    conn =
      ctx.conn
      |> log_in_account(ctx.creator.account, ctx.company)
      |> then(fn conn ->
        original_token = get_session(conn, :account_token)

        conn =
          conn
          |> put_session(:oauth_cli_auth_session_id, session.id)
          |> put_session(:oauth_redirect_to, "/cli-login/#{session.id}/success")
          |> fetch_flash()
          |> Plug.Conn.assign(:ueberauth_auth, %{
            info: %{
              email: other_creator.account.email,
              image: "http://example.com/avatar.png",
              name: other_creator.full_name
            }
          })
          |> get("/accounts/auth/google/callback", %{"provider" => "google"})

        {conn, original_token}
      end)

    {conn, original_token} = conn
    conn = approve(conn)
    updated_session = Repo.get!(CliAuthSession, session.id)

    assert redirected_to(conn) == "/cli-login/#{session.id}/success"
    assert updated_session.status == :authenticated
    assert updated_session.account_id == other_creator.account.id
    assert get_session(conn, :account_token) == original_token
  end

  test "google signup callback rejects an existing google account without replacing the browser session", ctx do
    other_company = company_fixture(%{company_name: "Other Company"})
    other_creator = other_company |> Ecto.assoc(:people) |> Operately.Repo.one() |> Operately.Repo.preload(:account)
    invite =
      Operately.InviteLinksFixtures.personal_invite_link_fixture(%{
        company_id: other_company.id,
        person_id: other_creator.id,
        author_id: other_creator.id
      })

    {:ok, session, _raw_token} = CliAuthSession.create_pending_google_session(:signup)

    {conn, original_token} =
      ctx.conn
      |> log_in_account(ctx.creator.account, ctx.company)
      |> then(fn conn ->
        original_token = get_session(conn, :account_token)

        conn =
          conn
          |> put_session(:oauth_cli_auth_session_id, session.id)
          |> put_session(:oauth_redirect_to, "/cli-login/#{session.id}/success")
          |> fetch_flash()
          |> Plug.Conn.assign(:ueberauth_auth, %{
            info: %{
              email: other_creator.account.email,
              image: "http://example.com/avatar.png",
              name: other_creator.full_name
            }
          })
          |> get("/accounts/auth/google/callback", %{"provider" => "google", "invite_token" => invite.token})

        {conn, original_token}
      end)

    updated_session = Repo.get!(CliAuthSession, session.id)

    assert redirected_to(conn) == "/cli-login/#{session.id}/success"
    assert Repo.reload!(invite).is_active
    assert is_nil(Repo.reload!(other_creator.account).first_login_at)
    assert updated_session.status == :failed
    assert updated_session.failure_reason == CliAuthSession.existing_account_reason()
    assert get_session(conn, :account_token) == original_token
  end

  test "test_google completes cli auth without creating a browser session", ctx do
    {:ok, session, _raw_token} = CliAuthSession.create_pending_google_session()

    conn =
      get(put_session(ctx.conn, :cli_login_request_id, session.id), "/accounts/auth/test_google", %{
        "account_id" => ctx.creator.account.id,
        "redirect_to" => "/cli-login/#{session.id}/success"
      })

    conn = approve(conn)
    updated_session = Repo.get!(CliAuthSession, session.id)

    assert redirected_to(conn) == "/cli-login/#{session.id}/success"
    assert updated_session.status == :authenticated
    assert updated_session.account_id == ctx.creator.account.id
    refute get_session(conn, :account_token)
  end

  test "test_google creates a new account for cli signup without creating a browser session", ctx do
    email = "test-google-signup@example.com"
    {:ok, session, _raw_token} = CliAuthSession.create_pending_google_session(:signup)

    conn =
      get(put_session(ctx.conn, :cli_login_request_id, session.id), "/accounts/auth/test_google", %{
        "email" => email,
        "name" => "Test Google Signup",
        "redirect_to" => "/cli-login/#{session.id}/success"
      })

    conn = approve(conn)
    updated_session = Repo.get!(CliAuthSession, session.id)
    created_account = Operately.People.get_account_by_email(email)

    assert redirected_to(conn) == "/cli-login/#{session.id}/success"
    assert updated_session.status == :authenticated
    assert updated_session.account_id == created_account.id
    refute get_session(conn, :account_token)
  end

  test "test_google rejects an existing account during cli signup without creating a browser session", ctx do
    {:ok, session, _raw_token} = CliAuthSession.create_pending_google_session(:signup)

    conn =
      get(put_session(ctx.conn, :cli_login_request_id, session.id), "/accounts/auth/test_google", %{
        "account_id" => ctx.creator.account.id,
        "redirect_to" => "/cli-login/#{session.id}/success"
      })

    updated_session = Repo.get!(CliAuthSession, session.id)

    assert redirected_to(conn) == "/cli-login/#{session.id}/success"
    assert updated_session.status == :failed
    assert updated_session.failure_reason == CliAuthSession.existing_account_reason()
    refute get_session(conn, :account_token)
  end
end
