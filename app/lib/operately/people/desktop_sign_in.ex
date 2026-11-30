defmodule Operately.People.DesktopSignIn do
  import Ecto.Query

  alias Operately.People.{Account, AccountToken}
  alias Operately.Repo

  @validity_minutes 2

  def new_verifier, do: :crypto.strong_rand_bytes(32) |> Base.url_encode64(padding: false)

  def challenge(verifier), do: :crypto.hash(:sha256, verifier) |> Base.url_encode64(padding: false)

  def issue(account, challenge) do
    code = new_verifier()
    token = %AccountToken{account_id: account.id, context: "desktop:" <> challenge, token: :crypto.hash(:sha256, code)}

    Repo.transaction(fn ->
      from(t in AccountToken, where: t.account_id == ^account.id and like(t.context, "desktop:%") and t.inserted_at <= ago(@validity_minutes, "minute"))
      |> Repo.delete_all()

      Repo.insert!(token)
      code
    end)
  end

  def redeem(verifier, code) when is_binary(verifier) and is_binary(code) and byte_size(code) == 43 do
    query =
      AccountToken.token_and_context_query(:crypto.hash(:sha256, code), "desktop:" <> challenge(verifier))
      |> where([t], t.inserted_at > ago(@validity_minutes, "minute"))
      |> select([t], t.account_id)

    case Repo.delete_all(query) do
      {1, [id]} -> Repo.one(from a in Account, where: a.id == ^id and is_nil(a.deleted_at))
      _ -> nil
    end
  end

  def redeem(_, _), do: nil
end
