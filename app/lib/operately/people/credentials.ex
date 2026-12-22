defmodule Operately.People.Credentials do
  import Ecto.Query

  alias Ecto.Multi
  alias Operately.Mcp.Operations.Grant
  alias Operately.People.{Account, AccountToken, ApiToken, CliAuthSession, EmailActivationCode}

  def revoke(account) do
    email = Account.normalize_email(account.email)

    Multi.new()
    |> Multi.update(:credential_version, Ecto.Changeset.change(account, credential_version: Ecto.UUID.generate()))
    |> revoke_sessions(account)
    |> Multi.delete_all(:email_codes, from(c in EmailActivationCode, where: c.email == ^email))
    |> Multi.run(:mcp_grants, fn _, _ -> {:ok, Grant.revoke_all(account)} end)
    |> Operately.Repo.transaction()
  end

  def revoke_sessions(multi, account) do
    multi
    |> Multi.delete_all(:account_tokens, AccountToken.account_and_contexts_query(account, :all))
    |> Multi.delete_all(:cli_auth_sessions, from(s in CliAuthSession, where: s.account_id == ^account.id))
    |> Multi.delete_all(:api_tokens, api_tokens_query(account.id))
  end

  defp api_tokens_query(account_id) do
    from(t in ApiToken,
      join: p in assoc(t, :person),
      where: p.account_id == ^account_id
    )
  end
end
