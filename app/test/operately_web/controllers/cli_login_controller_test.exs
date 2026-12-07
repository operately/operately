defmodule OperatelyWeb.CliLoginControllerTest do
  use OperatelyWeb.ConnCase

  alias Operately.People.CliAuthSession
  alias Operately.Repo

  import Operately.CompaniesFixtures

  setup %{conn: conn} do
    previous_allow_login_with_google = Application.get_env(:operately, :allow_login_with_google)
    Application.put_env(:operately, :allow_login_with_google, true)

    on_exit(fn ->
      Application.put_env(:operately, :allow_login_with_google, previous_allow_login_with_google)
    end)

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
    {:ok, _} = CliAuthSession.complete_google_auth(session, ctx.creator.account)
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
    assert get_session(conn, :oauth_cli_auth_session_id) == session.id
  end

  test "success page does not leak the bootstrap token", ctx do
    {:ok, session, raw_token} = CliAuthSession.create_pending_google_session()
    assert {:ok, _session} = CliAuthSession.complete_google_auth(session, ctx.creator.account)

    conn = get(ctx.conn, "/cli-login/#{session.id}/success")

    assert html_response(conn, 200) =~ "Authentication Complete"
    refute conn.resp_body =~ raw_token
  end

  test "google callback completes the cli auth session and redirects to the success page", ctx do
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
          email: ctx.creator.account.email,
          image: "http://example.com/avatar.png",
          name: ctx.creator.full_name
        }
      })
      |> get("/accounts/auth/google/callback", %{"provider" => "google"})

    updated_session = Repo.get!(CliAuthSession, session.id)

    assert redirected_to(conn) == "/cli-login/#{session.id}/success"
    assert updated_session.status == :authenticated
    assert updated_session.account_id == ctx.creator.account_id
    refute get_session(conn, :account_token)
  end

  test "google callback authenticates a no-company account without creating a browser session", ctx do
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
      |> get("/accounts/auth/google/callback", %{"provider" => "google"})

    updated_session = Repo.get!(CliAuthSession, session.id)

    assert redirected_to(conn) == "/cli-login/#{session.id}/success"
    assert updated_session.status == :authenticated
    assert updated_session.account_id == lonely_account.id
    assert is_nil(updated_session.failure_reason)
    refute get_session(conn, :account_token)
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
    assert get_session(conn, :oauth_cli_auth_session_id) == session.id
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
      get(ctx.conn, "/accounts/auth/test_google", %{
        "account_id" => ctx.creator.account.id,
        "cli_auth_session_id" => session.id,
        "redirect_to" => "/cli-login/#{session.id}/success"
      })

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
      get(ctx.conn, "/accounts/auth/test_google", %{
        "email" => email,
        "name" => "Test Google Signup",
        "cli_auth_session_id" => session.id,
        "redirect_to" => "/cli-login/#{session.id}/success"
      })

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
      get(ctx.conn, "/accounts/auth/test_google", %{
        "account_id" => ctx.creator.account.id,
        "cli_auth_session_id" => session.id,
        "redirect_to" => "/cli-login/#{session.id}/success"
      })

    updated_session = Repo.get!(CliAuthSession, session.id)

    assert redirected_to(conn) == "/cli-login/#{session.id}/success"
    assert updated_session.status == :failed
    assert updated_session.failure_reason == CliAuthSession.existing_account_reason()
    refute get_session(conn, :account_token)
  end
end
