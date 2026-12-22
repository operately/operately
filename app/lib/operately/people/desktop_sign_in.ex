defmodule Operately.People.DesktopSignIn do
  import Ecto.Query

  alias Operately.People.AccountToken
  alias Operately.Repo

  @validity_minutes 2

  def new_verifier, do: :crypto.strong_rand_bytes(32) |> Base.url_encode64(padding: false)

  def challenge(verifier), do: :crypto.hash(:sha256, verifier) |> Base.url_encode64(padding: false)

  def issue(account, challenge) do
    code = new_verifier()
    token = %AccountToken{account_id: account.id, context: "desktop:" <> challenge, token: :crypto.hash(:sha256, code)}

    Operately.AccountRestrictions.with_access(account, fn ->
      from(t in AccountToken, where: t.account_id == ^account.id and like(t.context, "desktop:%") and t.inserted_at <= ago(@validity_minutes, "minute"))
      |> Repo.delete_all()

      Repo.insert!(token)
      {:ok, code}
    end)
  end

  def redeem(verifier, code) when is_binary(verifier) and is_binary(code) and byte_size(code) == 43 do
    query =
      AccountToken.token_and_context_query(:crypto.hash(:sha256, code), "desktop:" <> challenge(verifier))
      |> where([t], t.inserted_at > ago(@validity_minutes, "minute"))
      |> select([t], t.account_id)

    Repo.transact(fn ->
      with id when is_binary(id) <- Repo.one(query),
           {:ok, account} <- Operately.AccountRestrictions.lock_access(id),
           {1, _} <- Repo.delete_all(query) do
        {:ok, account}
      else
        {:error, {:rate_limited, _}} = error -> error
        _ -> {:error, :forbidden}
      end
    end)
    |> case do
      {:ok, account} -> account
      {:error, :forbidden} -> nil
      error -> error
    end
  end

  def redeem(_, _), do: nil
end
