defmodule OperatelyWeb.Plugs.AccountAccessTest do
  use OperatelyWeb.ConnCase

  alias Operately.{AccountRestrictions, People, RateLimit, Repo}
  alias Operately.People.{CliAuthSession, DesktopSignIn}
  alias Operately.Support.Factory
  alias OperatelyWeb.ApiSocket

  setup ctx do
    ctx = ctx |> Factory.setup() |> Factory.add_account(:admin)
    {:ok, admin} = People.Account.promote_to_admin(ctx.admin)
    %{ctx | admin: admin}
  end

  test "the 301st request throttles the account and only local counters disappear on restart", ctx do
    for _ <- 1..300 do
      assert :ok = AccountRestrictions.count_request(ctx.account)
      assert :ok = AccountRestrictions.count_request(ctx.admin)
    end

    assert {:error, {:rate_limited, _}} = AccountRestrictions.count_request(ctx.account)
    :ok = Supervisor.terminate_child(Operately.Supervisor, RateLimit)
    {:ok, _} = Supervisor.restart_child(Operately.Supervisor, RateLimit)

    assert :ok = AccountRestrictions.count_request(ctx.admin)
    assert {:error, {:rate_limited, _}} = AccountRestrictions.check_access(ctx.account)
  end

  describe "account request volume" do
    setup %{limit: limit} do
      previous = Application.fetch_env!(:operately, :account_rate_limit)
      Application.put_env(:operately, :account_rate_limit, %{previous | limit: limit})
      on_exit(fn -> Application.put_env(:operately, :account_rate_limit, previous) end)
    end

    @tag limit: 1
    test "requests that passed access checks together cannot slip past a concurrent throttle", ctx do
      assert :ok = AccountRestrictions.count_request(ctx.account)
      assert :ok = AccountRestrictions.check_access(ctx.account)
      assert :ok = AccountRestrictions.check_access(ctx.account)

      assert {:error, {:rate_limited, _}} = AccountRestrictions.count_request(ctx.account)
      assert {:error, {:rate_limited, _}} = AccountRestrictions.count_request(ctx.account)
      assert Repo.get_by!(AccountRestrictions.Event, account_id: ctx.account.id, kind: :high_volume).count == 2
    end

    @tag limit: 1
    test "restoring access clears a concurrent threshold crossing on another instance", ctx do
      assert :ok = AccountRestrictions.count_request(ctx.account)
      assert :ok = AccountRestrictions.check_access(ctx.account)

      # Another instance commits its own signal before the local request takes the lock.
      {:ok, first} = AccountRestrictions.record(ctx.account, :high_volume, Ecto.UUID.generate(), 2)
      assert {:error, {:rate_limited, _}} = AccountRestrictions.count_request(ctx.account)
      assert AccountRestrictions.current(ctx.account).expires_at == first.expires_at

      restore(ctx)
      assert :ok = AccountRestrictions.count_request(ctx.account)
      assert {:error, {:rate_limited, _}} = AccountRestrictions.count_request(ctx.account)
    end

    @tag limit: 2
    test "valid tokens count even when route matching or input validation fails", ctx do
      {:ok, _, api_token} = People.create_api_token(ctx.creator)
      {:ok, _, cli_token} = CliAuthSession.create_authenticated_session(ctx.account)

      assert get(bearer(api_token), "/api/external/v1/people/unknown").status == 404
      assert get(bearer(cli_token), "/api/v2/cli_auth/status", %{unknown: true}).status == 400
      assert get(bearer(api_token), "/api/external/v1/people/another").status == 429
    end

    @tag limit: 4
    test "shares one budget across web, CLI and another company's API token", ctx do
      ctx = Factory.add_company(ctx, :second, ctx.account)
      {:ok, _, api_token} = People.create_api_token(People.get_person(ctx.account, ctx.second))
      {:ok, _, cli_token} = CliAuthSession.create_authenticated_session(ctx.account)
      browser = log_in_account(ctx.conn, ctx.account, ctx.company)
      cli = put_req_header(browser, "authorization", "Bearer " <> cli_token)

      assert get(browser, "/api/v2/companies/list").status == 200
      assert get(cli, "/api/v2/cli_auth/status").status == 200
      assert get(bearer(cli_token), "/api/v2/cli_auth/status").status == 200
      assert get(bearer(api_token), "/api/external/v1/people/get_me").status == 200

      response = get(log_in_account(build_conn(), ctx.account, ctx.company), "/api/v2/companies/list")
      assert response.status == 429
      assert [seconds] = get_resp_header(response, "retry-after")
      assert String.to_integer(seconds) in 295..300

      assert get(bearer(api_token), "/api/external/v1/people/get_me").status == 429
      event = Repo.get_by!(AccountRestrictions.Event, account_id: ctx.account.id, kind: :high_volume)
      assert event.count == 5
      assert DateTime.diff(event.expires_at, event.occurred_at) == 300
    end

    @tag limit: 1
    test "attributes support requests to the acting administrator", ctx do
      {:ok, session} = OperatelyEE.SupportSession.create_support_session_token(ctx.admin, ctx.company)
      conn = log_in_account(ctx.conn, ctx.admin, ctx.company) |> put_req_cookie("support_session_token", session)
      response = get(conn, "/api/v2/get_theme")
      assert response.assigns.current_person.id == ctx.creator.id
      assert get(log_in_account(build_conn(), ctx.admin), "/admin/api/v1/get_account_restrictions", %{account_id: ctx.account.id}).status == 429
      assert get(log_in_account(build_conn(), ctx.account), "/api/v2/companies/list").status == 200
    end

    @tag limit: 1
    test "excludes sign-out, inactive CLI sessions and blocked requests and starts fresh after restore", ctx do
      {:ok, session, token} = CliAuthSession.create_authenticated_session(ctx.account)
      session |> Ecto.Changeset.change(status: :consumed) |> Repo.update!()
      get(bearer(token), "/api/v2/cli_auth/status")
      assert delete(log_in_account(ctx.conn, ctx.account), "/accounts/log_out").status == 200
      browser = log_in_account(build_conn(), ctx.account)
      assert get(browser, "/api/v2/companies/list").status == 200
      assert get(browser, "/api/v2/companies/list").status == 429
      assert get(browser, "/api/v2/companies/list").status == 429
      restore(ctx)
      assert get(browser, "/api/v2/companies/list").status == 200
      assert get(browser, "/api/v2/companies/list").status == 429
    end
  end

  test "throttling covers browser, external and CLI requests without revoking credentials or blocking sign-out", ctx do
    conn = log_in_account(ctx.conn, ctx.account)
    {:ok, _, api_token} = People.create_api_token(ctx.creator)
    {:ok, _, cli_token} = CliAuthSession.create_authenticated_session(ctx.account)
    {:ok, _} = AccountRestrictions.record(ctx.account, :high_volume, Ecto.UUID.generate(), 301)

    requests = [
      get(conn, "/api/v2/companies/list"),
      get(bearer(api_token), "/api/external/v1/people/get_me"),
      get(bearer(cli_token), "/api/v2/cli_auth/status")
    ]

    for response <- requests do
      assert response.status == 429
      assert [seconds] = get_resp_header(response, "retry-after")
      assert String.to_integer(seconds) in 1..300
    end

    assert {:ok, _} = People.authenticate_api_token(api_token)
    assert {:ok, _} = CliAuthSession.authenticate(cli_token)
    assert delete(conn, "/accounts/log_out").status == 200
  end

  test "a timed suspension expires without reactivating a previous session or pending approval", ctx do
    old = People.generate_account_session_token(ctx.account)
    past = DateTime.add(DateTime.utc_now(), -86_401, :second)
    {:ok, _} = AccountRestrictions.record(ctx.account, :internal_network_blocked, Ecto.UUID.generate(), 2, now: past)
    refute People.get_account_by_session_token(old)
    assert {:error, :forbidden} = DesktopSignIn.issue(ctx.account, "stale")
    assert {:ok, _} = DesktopSignIn.issue(Repo.reload!(ctx.account), "fresh")
  end

  test "suspension revokes all memberships' credentials and pending desktop approvals, preserving other accounts", ctx do
    ctx = ctx |> Factory.add_company(:second, ctx.account) |> Factory.add_company_member(:colleague, account: :admin)
    {:ok, _, colleague_token} = People.create_api_token(ctx.colleague)
    other = People.generate_account_session_token(ctx.admin)
    session = People.generate_account_session_token(ctx.account)
    {:ok, _, cli} = CliAuthSession.create_authenticated_session(ctx.account)
    {:ok, _, first} = People.create_api_token(ctx.creator)
    {:ok, _, second} = People.create_api_token(People.get_person(ctx.account, ctx.second))
    verifier = DesktopSignIn.new_verifier()
    {:ok, code} = DesktopSignIn.issue(ctx.account, DesktopSignIn.challenge(verifier))

    assert {:ok, _} = AccountRestrictions.review(ctx.account, :suspend, ctx.admin, "Review")
    refute People.get_account_by_session_token(session)
    assert People.get_account_by_session_token(other).id == ctx.admin.id
    assert {:ok, _} = People.authenticate_api_token(colleague_token)
    assert {:error, :unauthorized} = CliAuthSession.authenticate(cli)
    assert {:error, :unauthorized} = People.authenticate_api_token(first)
    assert {:error, :unauthorized} = People.authenticate_api_token(second)
    assert {:error, :forbidden} = CliAuthSession.create_authenticated_session(ctx.account)
    assert {:error, :forbidden} = People.create_api_token(ctx.creator)
    assert {:error, :forbidden} = Operately.Operations.CompanyAdding.run(%{company_name: "Blocked", title: "Owner"}, ctx.account)

    restore(ctx)
    refute DesktopSignIn.redeem(verifier, code)
    refute People.get_account_by_session_token(session)
    assert {:error, :unauthorized} = People.authenticate_api_token(first)
    fresh = People.generate_account_session_token(Repo.reload!(ctx.account))
    assert People.get_account_by_session_token(fresh).id == ctx.account.id
  end

  test "restoring a site administrator does not resume an old support session", ctx do
    {:ok, session} = OperatelyEE.SupportSession.create_support_session_token(ctx.admin, ctx.company)
    assert {:ok, _} = OperatelyEE.SupportSession.get_as_person(session, ctx.admin, ctx.company)
    past = DateTime.add(DateTime.utc_now(), -86_401, :second)
    {:ok, _} = AccountRestrictions.record(ctx.admin, :internal_network_blocked, Ecto.UUID.generate(), 2, now: past)
    assert {:error, :not_support_session} = OperatelyEE.SupportSession.get_as_person(session, Repo.reload!(ctx.admin), ctx.company)
  end

  test "disconnects active sockets and keeps their signed tokens invalid after restoration", ctx do
    legacy = Phoenix.Token.sign(OperatelyWeb.Endpoint, "api-socket-token", ctx.account.id)
    assert {:ok, _} = ApiSocket.connect(%{"token" => legacy}, %Phoenix.Socket{}, %{})
    token = ApiSocket.gen_token(%{assigns: %{current_account: ctx.account}})
    assert {:ok, socket} = ApiSocket.connect(%{"token" => token}, %Phoenix.Socket{}, %{})
    topic = ApiSocket.id(socket)
    OperatelyWeb.Endpoint.subscribe(topic)
    {:ok, _} = AccountRestrictions.record(ctx.account, :internal_network_blocked, Ecto.UUID.generate(), 2)
    assert_receive %Phoenix.Socket.Broadcast{topic: ^topic, event: "disconnect"}
    assert {:error, :unauthorized} = ApiSocket.connect(%{"token" => token}, %Phoenix.Socket{}, %{})
    restore(ctx)
    assert {:error, :unauthorized} = ApiSocket.connect(%{"token" => token}, %Phoenix.Socket{}, %{})
    assert {:error, :unauthorized} = ApiSocket.connect(%{"token" => legacy}, %Phoenix.Socket{}, %{})
    fresh = ApiSocket.gen_token(%{assigns: %{current_account: Repo.reload!(ctx.account)}})
    assert {:ok, _} = ApiSocket.connect(%{"token" => fresh}, %Phoenix.Socket{}, %{})
  end

  defp restore(ctx) do
    snapshot = AccountRestrictions.restore_snapshot(ctx.account)
    assert {:ok, _} = AccountRestrictions.review(ctx.account, {:restore, snapshot}, ctx.admin, "Resolved")
  end

  defp bearer(token), do: put_req_header(build_conn(), "authorization", "Bearer " <> token)
end
