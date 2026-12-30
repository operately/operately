defmodule OperatelyWeb.AccountOauthControllerTest do
  use OperatelyWeb.ConnCase

  import Mock
  import Operately.CompaniesFixtures
  import Operately.PeopleFixtures
  import Operately.InviteLinksFixtures

  alias Operately.Billing
  alias OperatelyWeb.Paths

  setup do
    for key <- [:allow_login_with_google, :allow_signup_with_google] do
      previous = Application.fetch_env!(:operately, key)
      Application.put_env(:operately, key, true)
      on_exit(fn -> Application.put_env(:operately, key, previous) end)
    end

    conn = build_conn()
    company = company_fixture(%{name: "Test Company"})

    {:ok, conn: conn, company: company}
  end

  test "a failed callback leaves the pending CLI request intact until the next sign-in", ctx do
    {:ok, session, _} = Operately.People.CliAuthSession.create_pending_google_session()

    failed =
      ctx.conn
      |> init_test_session(%{
        oauth_cli_auth_session_id: session.id,
        oauth_redirect_to: Paths.cli_login_success_path(session.id),
        oauth_invite_token: "cli-invite"
      })
      |> get("/accounts/auth/google/callback")

    assert get_session(failed, :oauth_cli_auth_session_id) == session.id
    conn = get(recycle(failed), "/accounts/auth/google")
    refute get_session(conn, :oauth_cli_auth_session_id)
    refute get_session(conn, :oauth_invite_token)
    refute get_session(conn, :oauth_redirect_to)
    assert Operately.Repo.reload!(session).status == :pending
  end

  describe "callback/2" do
    test "disabled Google login rejects existing accounts even when signup is enabled", ctx do
      Application.put_env(:operately, :allow_login_with_google, false)
      account = account_fixture()

      conn = get(ctx.conn, "/accounts/auth/test_google", %{account_id: account.id})

      refute get_session(conn, :account_token)
      assert redirected_to(conn) == "/"
    end

    test "disabled Google signup prevents account creation through a company invite", ctx do
      Application.put_env(:operately, :allow_signup_with_google, false)
      author = person_fixture_with_account(%{company_id: ctx.company.id})
      {:ok, invite} = Operately.InviteLinks.create_invite_link(%{company_id: ctx.company.id, author_id: author.id})
      email = unique_account_email()

      conn = get(ctx.conn, "/accounts/auth/test_google", %{email: email, invite_token: invite.token})

      refute Operately.People.get_account_by_email(email)
      refute get_session(conn, :account_token)
    end

    test "CLI Google login without an invite token revokes personal provisioning invitations", ctx do
      invites = personal_invites_across_companies_fixture()
      account = invites.account
      assert is_nil(account.first_login_at)
      {:ok, session, _token} = Operately.People.CliAuthSession.create_pending_google_session()

      conn =
        ctx.conn
        |> init_test_session(%{oauth_cli_auth_session_id: session.id})
        |> assign(:ueberauth_auth, %{info: %{email: account.email, name: account.full_name, image: "http://example.com/image.png"}})
        |> get("/accounts/auth/google/callback", %{"provider" => "google"})

      assert redirected_to(conn) == Paths.cli_login_approval_path(session.id)
      assert Operately.Repo.reload!(invites.invitation_a).is_active
      page = get(recycle(conn), redirected_to(conn))
      [nonce] = page.resp_body |> Floki.parse_document!() |> Floki.attribute("input[name=nonce]", "value")
      conn = post(recycle(page), Paths.cli_login_approval_path(session.id), %{decision: "approve", nonce: nonce})
      assert redirected_to(conn) == Paths.cli_login_success_path(session.id)
      refute get_session(conn, :account_token)
      assert Operately.Repo.reload!(session).status == :authenticated
      assert Operately.Repo.reload!(session).account_id == account.id
      assert Operately.Repo.reload!(account).first_login_at
      refute Operately.Repo.reload!(invites.invitation_a).is_active
    end

    test "resumes template creation after Google authentication", ctx do
      account = account_fixture()
      path = "/templates/example/use"

      conn = ctx.conn
      |> init_test_session(%{oauth_redirect_to: path})
      |> assign(:ueberauth_auth, %{info: %{email: account.email, name: account.full_name, image: "http://example.com/image.png"}})
      |> get("/accounts/auth/google/callback", %{"provider" => "google"})

      assert redirected_to(conn) == path
      refute get_session(conn, :oauth_redirect_to)
      assert get_session(conn, :account_token)
    end

    test "invitation signup uses saved OAuth attribution during browser login", ctx do
      account = account_fixture()
      previous = Application.get_env(:operately, :conversion_analytics)
      Application.put_env(:operately, :conversion_analytics, enabled: true, token: "test")
      on_exit(fn -> Application.put_env(:operately, :conversion_analytics, previous) end)

      Oban.Testing.with_testing_mode(:manual, fn ->
        Operately.Analytics.provision_account(account)

        conn =
          ctx.conn
          |> init_test_session(%{analytics_context: %{attribution: %{"utm_source" => "before-google"}}})
          |> assign(:ueberauth_auth, %{info: %{email: account.email, name: account.full_name, image: "http://example.com/image.png"}})
          |> get("/accounts/auth/google/callback", %{"provider" => "google"})

        assert conn.status == 302
        assert get_session(conn, :account_token)
        refute get_session(conn, :analytics_context)
        state = Operately.Repo.get!(Operately.Analytics.AccountState, account.id)
        assert state.completed_at
        assert state.attribution == %{"utm_source" => "before-google"}

        jobs = Operately.Repo.all(Oban.Job) |> Enum.filter(&(&1.worker == "Operately.Analytics.Delivery"))
        assert [job] = jobs
        assert job.args["event"]["event"] == "signup_completed"
        assert job.args["event"]["properties"]["acquisition"] == state.attribution
      end)
    end

    test "Google signup can create an account when login is disabled", ctx do
      Application.put_env(:operately, :allow_login_with_google, false)

      conn = Plug.Conn.assign(ctx.conn, :ueberauth_auth, %{
        info: %{
          email: "john@example.localhost",
          image: "http://example.com/image.png",
          name: "John Doe"
        }
      })

      conn = get(conn, "/accounts/auth/google/callback", %{"provider" => "google"})
      assert conn.status == 302

      assert Operately.People.get_account_by_email("john@example.localhost")
    end

    test "when a person with the given email exists in the company", ctx do
      assert length(Operately.People.list_people(ctx.company.id)) == 1 # company creator

      person = person_fixture_with_account(%{company_id: ctx.company.id, email: "i.exist@text.com"})

      conn = Plug.Conn.assign(ctx.conn, :ueberauth_auth, %{
        info: %{
          email: person.email,
          image: "http://example.com/image.png",
          name: "Michael Bolton"
        }
      })

      conn = get(conn, "/accounts/auth/google/callback", %{"provider" => "google"})
      assert conn.status == 302

      people = Operately.People.list_people(ctx.company.id)
      assert length(people) == 2 # company creator + person

      saved_person = Operately.People.get_person_by_email(ctx.company, person.email)
      assert saved_person.email == "i.exist@text.com"
      assert saved_person.id == person.id
      assert saved_person.avatar_url == "http://example.com/image.png"

      saved_account = Operately.Repo.preload(saved_person, :account).account
      assert saved_account.email == "i.exist@text.com"
    end

    test "when the account exists, but the avatar_url is different, it updates the avatar_url", ctx do
      assert length(Operately.People.list_people(ctx.company.id)) == 1 # company creator

      person = person_fixture_with_account(%{
        company_id: ctx.company.id,
        email: "exist@text.com",
        avatar_url: "http://example.com/old-image.png"
      })

      conn = Plug.Conn.assign(ctx.conn, :ueberauth_auth, %{
        info: %{
          email: person.email,
          image: "http://example.com/new-image.png",
          name: "Test User"
        }
      })

      conn = get(conn, "/accounts/auth/google/callback", %{"provider" => "google"})
      assert conn.status == 302

      assert length(Operately.People.list_people(ctx.company.id)) == 2 # company creator + person

      saved_person = Operately.People.get_person_by_email(ctx.company, person.email)
      assert saved_person.avatar_url == "http://example.com/new-image.png"
    end

    test "an existing account can accept an invite when Google signup is disabled", ctx do
      Application.put_env(:operately, :allow_signup_with_google, false)

      author = person_fixture_with_account(%{company_id: ctx.company.id})

      person =
        person_fixture_with_account(%{
          company_id: ctx.company.id,
          email: "invited@example.com",
          has_open_invitation: true
        })

      invite_link =
        personal_invite_link_fixture(%{
          company_id: ctx.company.id,
          author_id: author.id,
          person_id: person.id
        })

      conn =
        Plug.Conn.assign(ctx.conn, :ueberauth_auth, %{
          info: %{
            email: person.email,
            image: "http://example.com/image.png",
            name: person.full_name
          }
        })

      conn =
        get(conn, "/accounts/auth/google/callback", %{
          "provider" => "google",
          "invite_token" => invite_link.token
        })

      assert conn.status == 302
      assert redirected_to(conn) == Paths.home_path(ctx.company)
    end

    test "when a company-wide invite is blocked, redirects to the full company page", ctx do
      company = enable_billing(ctx.company)
      fill_company_to_member_limit(company)

      author = person_fixture_with_account(%{company_id: company.id})

      {:ok, invite_link} =
        Operately.InviteLinks.create_invite_link(%{
          company_id: company.id,
          author_id: author.id
        })

      conn =
        Plug.Conn.assign(ctx.conn, :ueberauth_auth, %{
          info: %{
            email: "blocked@example.com",
            image: "http://example.com/image.png",
            name: "Blocked User"
          }
        })

      conn =
        get(conn, "/accounts/auth/google/callback", %{
          "provider" => "google",
          "invite_token" => invite_link.token
        })

      assert conn.status == 302
      assert redirected_to(conn) == Paths.invite_join_full_path(invite_link.token)
    end

    test "when Google authentication fails, redirects home with an error flash", ctx do
      conn = get(ctx.conn, "/accounts/auth/google/callback")

      assert conn.status == 302
      assert redirected_to(conn) == "/"
      assert Phoenix.Flash.get(conn.assigns.flash, :error) == "Authentication failed"
    end
  end

  describe "OAuth redirect" do
    setup ctx do
      conn =
        ctx.conn
        |> Map.replace!(:secret_key_base, OperatelyWeb.Endpoint.config(:secret_key_base))
        |> init_test_session(%{})

      %{ctx | conn: conn}
    end

    test "a verified personal invitation waits for Join even when signup is disabled", ctx do
      Application.put_env(:operately, :allow_signup_with_google, false)
      author = person_fixture_with_account(%{company_id: ctx.company.id})
      person = person_fixture(%{company_id: ctx.company.id, email: unique_account_email()})
      {:ok, link} = Operately.InviteLinks.PersonalInvitation.create(author, person, :manual)
      request = get(ctx.conn, "/accounts/auth/google", %{invite_token: link.token})
      callback = google_callback(request, person, email_verified: true)
      assert redirected_to(callback) == Paths.join_path(link.token)
      refute get_session(callback, :account_token)
      refute Operately.People.get_account_by_email(person.email)

      joined = post(recycle(callback), "/accounts/join", %{token: link.token})
      assert redirected_to(joined) == Paths.home_path(ctx.company)
      account = Operately.People.get_account_by_session_token(get_session(joined, :account_token))
      assert account.confirmed_at
      assert Operately.Repo.reload!(person).account_id == account.id
    end

    test "choosing another Google account returns to the pending invitation for retry", ctx do
      author = person_fixture_with_account(%{company_id: ctx.company.id})
      person = person_fixture(%{company_id: ctx.company.id, email: unique_account_email()})
      {:ok, link} = Operately.InviteLinks.PersonalInvitation.create(author, person, :manual)
      request = get(ctx.conn, "/accounts/auth/google", %{invite_token: link.token})
      callback = google_callback(request, author, email_verified: true)
      assert redirected_to(callback) == Paths.join_path(link.token) <> "&retry=1"
      refute get_session(callback, :invitation_google)
      assert Operately.Repo.reload!(link).is_active
    end

    test "changing the invitation after Google sign-in requires a fresh approval", ctx do
      author = person_fixture_with_account(%{company_id: ctx.company.id})
      person = person_fixture(%{company_id: ctx.company.id, email: unique_account_email()})
      {:ok, link} = Operately.InviteLinks.PersonalInvitation.create(author, person, :email)
      request = get(ctx.conn, "/accounts/auth/google", %{invite_token: link.token})
      callback = google_callback(request, person, email_verified: true)
      {:ok, replacement} = Operately.InviteLinks.PersonalInvitation.resend(link, :manual)

      rejected = post(recycle(callback), "/accounts/join", %{token: replacement.token})
      assert redirected_to(rejected) == Paths.join_path(replacement.token) <> "&retry=1"
      refute get_session(rejected, :account_token)
      refute Operately.Repo.reload!(person).account_id
      assert Operately.Repo.reload!(replacement).is_active
    end

    test "CLI approval joins the invited company only after explicit consent", ctx do
      Application.put_env(:operately, :allow_signup_with_google, false)
      author = person_fixture_with_account(%{company_id: ctx.company.id})
      person = person_fixture(%{company_id: ctx.company.id, email: unique_account_email()})
      {:ok, link} = Operately.InviteLinks.PersonalInvitation.create(author, person, :email)
      {:ok, session, _} = Operately.People.CliAuthSession.create_pending_google_session()
      request = ctx.conn |> put_session(:cli_login_request_id, session.id) |> get("/accounts/auth/google", %{redirect_to: Paths.cli_login_success_path(session.id), invite_token: link.token})
      callback = google_callback(request, person, email_verified: true)
      assert redirected_to(callback) == Paths.cli_login_approval_path(session.id)
      page = get(recycle(callback), redirected_to(callback))
      [nonce] = page.resp_body |> Floki.parse_document!() |> Floki.attribute("input[name=nonce]", "value")
      refute Operately.People.get_account_by_email(person.email)
      approved = post(recycle(page), Paths.cli_login_approval_path(session.id), %{decision: "approve", nonce: nonce})
      refute get_session(approved, :account_token)
      assert %{status: :authenticated, account_id: id} = Operately.Repo.reload!(session)
      assert Operately.Repo.reload!(person).account_id == id
    end

    test "an unverified Google email cannot sign in to an existing account", %{conn: conn} do
      account = account_fixture()
      request = get(conn, "/accounts/auth/google")
      callback = google_callback(request, account, email_verified: false)

      assert redirected_to(callback) == "/"
      refute get_session(callback, :account_token)
      assert [%{message_key: "missing_email"}] = callback.assigns.ueberauth_failure.errors
    end

    test "stores redirect_to parameter during request phase", %{conn: conn} do
      conn = get(conn, "/accounts/auth/google?redirect_to=/company/goals")

      assert get_session(conn, :oauth_redirect_to) == "/company/goals"
    end

    test "a verified Google email signs in and restores the saved redirect", %{conn: conn} do
      account = account_fixture()
      request = get(conn, "/accounts/auth/google?redirect_to=/company/goals")
      callback = google_callback(request, account, email_verified: true)

      assert Operately.People.get_account_by_session_token(get_session(callback, :account_token)).id == account.id
      assert redirected_to(callback) == "/company/goals"
      refute get_session(callback, :oauth_redirect_to)
    end

    test "handles empty redirect_to parameter", %{conn: conn} do
      first_conn = get(conn, "/accounts/auth/google?redirect_to=")

      assert get_session(first_conn, :oauth_redirect_to) == nil

      conn =
        conn
        |> init_test_session(get_session(first_conn))
        |> fetch_flash()
        |> Plug.Conn.assign(:ueberauth_auth, %{
          info: %{
            email: "john@example.localhost",
            image: "http://example.com/image.png",
            name: "John Doe"
          }
        })
        |> get("/accounts/auth/google/callback", %{"provider" => "google"})

      assert redirected_to(conn) == "/"
    end
  end

  defp google_callback(request, account, email_verified: verified) do
    state = URI.decode_query(URI.parse(redirected_to(request)).query)["state"]
    profile = %{"sub" => "google-user", "email" => account.email, "email_verified" => verified, "name" => account.full_name}

    with_mock Ueberauth.Strategy.Google.OAuth,
      get_access_token: fn _, _ -> {:ok, OAuth2.AccessToken.new("test-token")} end,
      get: fn _, _ -> {:ok, %OAuth2.Response{status_code: 200, body: profile}} end do
      get(recycle(request), "/accounts/auth/google/callback", %{state: state, code: "test-code"})
    end
  end

  defp enable_billing(company) do
    Application.put_env(:operately, :billing_enabled, true)
    on_exit(fn -> Application.delete_env(:operately, :billing_enabled) end)

    Billing.create_product(%{
      provider: "polar",
      plan_family: "team",
      billing_interval: "monthly",
      polar_product_id: "oauth-team-monthly-#{company.id}",
      active: true
    })

    company
  end

  defp fill_company_to_member_limit(company) do
    needed_people = max(20 - Billing.active_member_count(company), 0)

    if needed_people > 0 do
      Enum.each(1..needed_people, fn index ->
        person_fixture_with_account(%{
          company_id: company.id,
          email: "oauth-limit-#{index}@example.com"
        })
      end)
    end
  end
end
