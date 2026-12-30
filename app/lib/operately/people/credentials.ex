defmodule Operately.People.Credentials do
  import Ecto.Query

  alias Ecto.Multi
  alias Operately.{AccountRestrictions, Repo}
  alias Operately.Mcp.Operations.Grant
  alias Operately.People.{Account, AccountToken, ApiToken, CliAuthSession, EmailActivationCode}

  @doc """
  Site-admin recovery after verifying the owner and address outside Operately.
  The replacement password must be delivered privately to the verified owner.
  Reload the account after suspension. Recovery leaves access restrictions in place.
  """
  def recover_manual_account(%Account{} = admin, %Account{} = account, password) when is_binary(password) do
    result =
      Repo.transact(fn ->
        with {:ok, %{site_admin: true}} <- AccountRestrictions.lock_access(admin),
             {:ok, %{password_only: true} = current} <- Repo.Locking.lock_for_update(Repo, account),
             true <- admin.id != account.id and current.email == account.email and current.credential_version == account.credential_version,
             false <- Account.valid_password?(current, password),
             {:ok, %{credential_version: revoked}} <- revoke(current) do
          pending = Operately.People.EmailChange.Shared.pending_query(current)
          Repo.update_all(pending, set: [invalidated_at: DateTime.utc_now(:second)])

          revoked
          |> Account.password_changeset(%{password: password})
          |> Ecto.Changeset.change(password_only: false)
          |> Repo.update()
        else
          true -> {:error, :password_unchanged}
          _ -> {:error, :forbidden}
        end
      end)

    if match?({:ok, _}, result), do: OperatelyWeb.ApiSocket.disconnect(account)
    result
  end

  def revoke(account) do
    email = Account.normalize_email(account.email)

    Multi.new()
    |> Multi.update(:credential_version, Ecto.Changeset.change(account, credential_version: Ecto.UUID.generate()))
    |> revoke_sessions(account)
    |> Multi.delete_all(:email_codes, from(c in EmailActivationCode, where: c.email == ^email))
    |> Multi.run(:mcp_grants, fn _, _ -> {:ok, Grant.revoke_all(account)} end)
    |> Repo.transaction()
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
