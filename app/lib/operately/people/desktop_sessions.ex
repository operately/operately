defmodule Operately.People.DesktopSessions do
  import Ecto.Query

  alias Operately.Blobs.Blob
  alias Operately.People.{AccountToken, Person}
  alias Operately.Repo

  def accounts(nil), do: []

  def accounts(device_hash) do
    profile_photo =
      from p in Person.scope_active(Person),
        where: p.account_id == parent_as(:session).account_id,
        where: not is_nil(p.avatar_blob_id) or p.avatar_url != "",
        order_by: [asc: p.inserted_at, asc: p.id],
        limit: 1,
        select: %{url: p.avatar_url, blob_id: p.avatar_blob_id}

    from([t, a] in AccountToken.valid_sessions(),
      as: :session,
      where: t.desktop_device_hash == ^device_hash,
      left_lateral_join: photo in subquery(profile_photo), on: true,
      order_by: a.email,
      select: {%{id: a.id, fullName: a.full_name, email: a.email}, photo.url, photo.blob_id}
    )
    |> Repo.all()
    |> Enum.map(fn {account, url, blob_id} ->
      Map.put(account, :avatarUrl, if(blob_id, do: "/desktop/avatars/#{blob_id}", else: url))
    end)
  end

  def avatar_blob(nil, _id), do: nil

  def avatar_blob(device_hash, id) do
    with {:ok, id} <- Ecto.UUID.cast(id) do
      from([t, a] in AccountToken.valid_sessions(),
        join: p in ^Person.scope_active(Person), on: p.account_id == a.id,
        join: b in Blob, on: b.id == p.avatar_blob_id and b.company_id == p.company_id,
        where: t.desktop_device_hash == ^device_hash and b.id == ^id and b.purpose == :company_file and b.status == :uploaded,
        where: like(b.content_type, "image/%"),
        distinct: true,
        select: b
      )
      |> Repo.one()
    else
      :error -> nil
    end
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
    Operately.AccountRestrictions.with_access(account, fn ->
      if previous_token do
        AccountToken.token_and_context_query(previous_token, "session")
        |> Repo.update_all(set: [desktop_device_hash: device_hash])
      end

      {token, record} = AccountToken.build_session_token(account)

      Repo.insert!(%{record | desktop_device_hash: device_hash},
        conflict_target: [:desktop_device_hash, :account_id],
        on_conflict: {:replace, [:token, :inserted_at]}
      )

      {:ok, token}
    end)
    |> case do
      {:ok, token} -> token
      error -> error
    end
  end
end
