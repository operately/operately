defmodule Operately.Mcp.Operations.TokenExchangeTest do
  use Operately.DataCase

  import Operately.CompaniesFixtures
  import Operately.PeopleFixtures

  alias Ecto.Adapters.SQL.Sandbox
  alias Operately.Companies.Company
  alias Operately.Mcp
  alias Operately.Mcp.{AccessToken, AuthorizationCode, Grant, RefreshToken, Token}
  alias Operately.Mcp.Operations.Grant, as: GrantOps
  alias Operately.Mcp.Operations.TokenExchange
  alias Operately.Repo

  test "overlapping authorization code exchanges issue only one token pair" do
    supervisor = start_supervised!(Task.Supervisor)

    Sandbox.unboxed_run(Repo, fn ->
      {grant, code, attrs} = committed_authorization_code()

      assert {:ok, exchanges} =
               Repo.transaction(fn ->
                 # Keep the code unused until both exchanges are waiting on its row.
                 Repo.one!(from c in AuthorizationCode, where: c.id == ^code.id, lock: "FOR UPDATE")

                 exchanges = for _ <- 1..2, do: start_exchange(supervisor, attrs)

                 Enum.each(exchanges, fn _ ->
                   assert_receive {:exchange_started, backend_pid}, 5_000
                   assert_waiting_on_lock(backend_pid)
                 end)

                 exchanges
               end)

      {successes, failures} = Enum.split_with(Task.await_many(exchanges, 5_000), &match?({:ok, _}, &1))
      assert failures == [{:error, :invalid_grant}]
      assert [{:ok, %{access_token: access_token, refresh_token: refresh_token}}] = successes

      assert Repo.reload!(code).consumed_at

      access_token_hash = Token.hash(access_token)
      refresh_token_hash = Token.hash(refresh_token)
      assert [%AccessToken{token_hash: ^access_token_hash}] = Repo.all(from t in AccessToken, where: t.grant_id == ^grant.id)
      assert [%RefreshToken{token_hash: ^refresh_token_hash}] = Repo.all(from t in RefreshToken, where: t.grant_id == ^grant.id)
    end)
  end

  test "a refresh waiting on suspension cannot issue successor credentials" do
    supervisor = start_supervised!(Task.Supervisor)
    parent = self()

    Sandbox.unboxed_run(Repo, fn ->
      {grant, _, attrs} = committed_authorization_code()
      account = Repo.get!(Operately.People.Account, grant.account_id)
      {:ok, tokens} = TokenExchange.exchange_authorization_code(attrs)
      refresh = Map.put(attrs, "refresh_token", tokens.refresh_token)

      try do
        {:ok, task} =
          Repo.transaction(fn ->
            {:ok, _} = Operately.AccountRestrictions.record(account, :internal_network_blocked, Ecto.UUID.generate(), 2)

            task = Task.Supervisor.async_nolink(supervisor, fn ->
              Sandbox.unboxed_run(Repo, fn ->
                %{rows: [[pid]]} = Repo.query!("SELECT pg_backend_pid()")
                send(parent, {:refresh_started, pid})
                TokenExchange.refresh_access_token(refresh)
              end)
            end)

            assert_receive {:refresh_started, pid}, 5_000
            assert_waiting_on_lock(pid)
            task
          end)

        assert {:error, :invalid_grant} = Task.await(task)
        assert Repo.reload!(grant).revoked_at
        assert {:error, :unauthorized} = TokenExchange.authenticate_access_token(tokens.access_token, grant.resource)
        refute Repo.exists?(from t in RefreshToken, where: t.grant_id == ^grant.id and is_nil(t.revoked_at))
      after
        Repo.delete_all(from e in Operately.AccountRestrictions.Event, where: e.account_id == ^account.id)
        Repo.delete_all(from i in Operately.AccountRestrictions.Incident, where: i.account_id == ^account.id)
      end
    end)
  end

  test "allows only one successor per refresh token" do
    account = account_fixture()
    company = company_fixture(%{company_name: "Unique Successor Co"}, account)
    grant = insert_grant!(account, company)
    previous = insert_refresh_token!(grant)

    insert_refresh_token!(grant, previous_token_id: previous.id)

    assert {:error, changeset} =
             %RefreshToken{}
             |> RefreshToken.changeset(%{
               grant_id: grant.id,
               token_hash: Token.hash("refresh-token-#{System.unique_integer()}"),
               resource: Mcp.canonical_resource_uri(),
               scopes: grant.scopes,
               expires_at: DateTime.add(Token.now(), 86_400, :second),
               previous_token_id: previous.id
             })
             |> Repo.insert()

    assert {"has already been taken", _} = changeset.errors[:previous_token_id]
  end

  defp committed_authorization_code do
    {:ok, {account, company, grant, code, attrs}} =
      Repo.transaction(fn ->
        %{account: account} = Factory.add_account(%{}, :account)
        company = Repo.insert!(Company.changeset(%{name: "Authorization Code Test"}))
        grant = insert_grant!(account, company)
        verifier = String.duplicate("v", 43)
        challenge = :crypto.hash(:sha256, verifier) |> Base.url_encode64(padding: false)

        {:ok, code, raw_code} =
          GrantOps.issue_authorization_code(grant, %{
            redirect_uri: grant.redirect_uri,
            resource: grant.resource,
            scopes: grant.scopes,
            code_challenge: challenge,
            code_challenge_method: "S256"
          })

        attrs = %{
          "client_id" => grant.client_id,
          "redirect_uri" => code.redirect_uri,
          "code" => raw_code,
          "code_verifier" => verifier,
          "resource" => code.resource
        }

        {account, company, grant, code, attrs}
      end)

    on_exit(fn ->
      Sandbox.unboxed_run(Repo, fn ->
        Repo.delete!(company)
        Repo.delete!(account)
      end)
    end)

    {grant, code, attrs}
  end

  defp start_exchange(supervisor, attrs) do
    parent = self()

    Task.Supervisor.async_nolink(supervisor, fn ->
      Sandbox.unboxed_run(Repo, fn ->
        %{rows: [[backend_pid]]} = Repo.query!("SELECT pg_backend_pid()")
        send(parent, {:exchange_started, backend_pid})
        TokenExchange.exchange_authorization_code(attrs)
      end)
    end)
  end

  defp assert_waiting_on_lock(backend_pid, attempts \\ 100) do
    %{rows: [[blocked]]} = Repo.query!("SELECT cardinality(pg_blocking_pids($1)) > 0", [backend_pid])

    if blocked or attempts == 0 do
      assert blocked, "authorization code exchange did not wait for a database lock"
    else
      Process.sleep(10)
      assert_waiting_on_lock(backend_pid, attempts - 1)
    end
  end

  defp insert_grant!(account, company) do
    %Grant{}
    |> Grant.changeset(%{
      account_id: account.id,
      company_id: company.id,
      client_id: "https://client.example.com/oauth/client.json",
      client_name: "Example MCP Client",
      redirect_uri: "https://client.example.com/callback",
      resource: Mcp.canonical_resource_uri(),
      scopes: ["mcp:read"]
    })
    |> Repo.insert!()
  end

  defp insert_refresh_token!(grant, attrs \\ []) do
    defaults = %{
      grant_id: grant.id,
      token_hash: Token.hash("refresh-token-#{System.unique_integer()}"),
      resource: Mcp.canonical_resource_uri(),
      scopes: grant.scopes,
      expires_at: DateTime.add(Token.now(), 86_400, :second)
    }

    %RefreshToken{}
    |> RefreshToken.changeset(Map.merge(defaults, Map.new(attrs)))
    |> Repo.insert!()
  end
end
