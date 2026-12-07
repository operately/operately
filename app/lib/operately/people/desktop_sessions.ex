defmodule Operately.People.DesktopSessions do
  import Ecto.Query

  alias Operately.People.AccountToken
  alias Operately.Repo

  def accounts(nil), do: []

  def accounts(device_hash) do
    from([t, a] in AccountToken.valid_sessions(),
      where: t.desktop_device_hash == ^device_hash,
      order_by: a.email,
      select: %{id: a.id, fullName: a.full_name, email: a.email}
    )
    |> Repo.all()
  end

  def lookup(nil, _id), do: nil

  def lookup(device_hash, id) do
    with {:ok, id} <- Ecto.UUID.cast(id) do
      from([t, a] in AccountToken.valid_sessions(),
        where: t.desktop_device_hash == ^device_hash and t.account_id == ^id,
        select: {a, t.token}
      )
      |> Repo.one()
    else
      :error -> nil
    end
  end

  # Existing desktop installations have an ordinary remembered session. Keep it
  # when the first additional account is approved.
  def approve(account, device_hash, previous_token) do
    {:ok, token} = Repo.transaction(fn ->
      if previous_token do
        AccountToken.token_and_context_query(previous_token, "session")
        |> Repo.update_all(set: [desktop_device_hash: device_hash])
      end

      {token, record} = AccountToken.build_session_token(account)

      Repo.insert!(%{record | desktop_device_hash: device_hash},
        conflict_target: [:desktop_device_hash, :account_id],
        on_conflict: {:replace, [:token, :inserted_at]}
      )

      token
    end)

    token
  end
end
