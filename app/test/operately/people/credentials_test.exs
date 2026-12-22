defmodule Operately.People.CredentialsTest do
  use Operately.DataCase, async: true

  alias Operately.{Mcp, People, Repo}
  alias Operately.People.{CliAuthSession, Credentials, EmailActivationCode}
  alias Operately.Support.Factory

  setup ctx do
    ctx = Factory.setup(ctx)
    ctx |> Factory.add_company(:second, ctx.account) |> Factory.add_company_member(:colleague)
  end

  test "revocation rotates the credential version and clears only the target account's credentials", ctx do
    session = People.generate_account_session_token(ctx.account)
    {:ok, _, cli} = CliAuthSession.create_authenticated_session(ctx.account)
    {:ok, _, first} = People.create_api_token(ctx.creator)
    {:ok, _, second} = People.create_api_token(People.get_person(ctx.account, ctx.second))
    {:ok, _, other} = People.create_api_token(ctx.colleague)
    code = Repo.insert!(%EmailActivationCode{email: ctx.account.email, code: "ABC123", expires_at: DateTime.add(Mcp.Token.now(), 300)})

    assert {:ok, _} = Credentials.revoke(ctx.account)

    assert Repo.reload!(ctx.account).credential_version != ctx.account.credential_version
    refute Repo.reload(code)
    refute People.get_account_by_session_token(session)
    assert {:error, :unauthorized} = CliAuthSession.authenticate(cli)
    assert {:error, :unauthorized} = People.authenticate_api_token(first)
    assert {:error, :unauthorized} = People.authenticate_api_token(second)
    assert {:ok, _} = People.authenticate_api_token(other)
  end

  test "revocation invalidates pending OAuth codes and grants across companies", ctx do
    request = %{
      client_id: "https://client.example.com/oauth/client.json",
      client: %{client_name: "Test Client", client_uri: nil},
      redirect_uri: "https://client.example.com/callback",
      resource: Mcp.canonical_resource_uri(),
      scopes: ["mcp:read"],
      code_challenge: "challenge",
      code_challenge_method: "S256"
    }

    {:ok, first} = Mcp.upsert_grant(ctx.account, ctx.company, request)
    {:ok, second} = Mcp.upsert_grant(ctx.account, ctx.second, request)
    {:ok, code, _} = Mcp.issue_authorization_code(first, request)
    {:ok, other} = Mcp.upsert_grant(Repo.preload(ctx.colleague, :account).account, ctx.company, request)

    assert {:ok, _} = Credentials.revoke(ctx.account)

    assert Repo.reload!(code).consumed_at
    assert Repo.reload!(first).revoked_at
    assert Repo.reload!(second).revoked_at
    refute Repo.reload!(other).revoked_at
  end
end
