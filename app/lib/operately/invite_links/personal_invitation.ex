defmodule Operately.InviteLinks.PersonalInvitation do
  @moduledoc """
  Personal invitations for people who have not linked an account yet.
  Callers authorize the action and create the person in the same transaction as the invitation.
  """

  import Ecto.Query
  alias Operately.{InviteLinks, People, Repo}
  alias Operately.InviteLinks.InviteLink
  alias Operately.People.{Account, Person}

  # Keep issuance off until the web and CLI acceptance flows ship together.
  def enabled?, do: Application.get_env(:operately, :pending_personal_invitations, false)

  def create(%Person{} = author, %Person{} = person, delivery, opts \\ []) when delivery in [:manual, :email] do
    Repo.transact(fn ->
      with {:ok, person} <- Repo.Locking.lock_for_update(Repo, person),
           {:ok, email} <- recipient_email(author, person),
           {:ok, link} <- reserve_address(author, person, email, delivery, opts) do
        bind_recipient(link)
      end
    end)
  end

  defp recipient_email(author, person) do
    email = Account.normalize_email(person.email)

    cond do
      person.company_id != author.company_id or not is_nil(person.account_id) or not Person.active?(person) or email in [nil, ""] ->
        {:error, :invalid_recipient}

      Repo.exists?(from l in InviteLink, where: l.person_id == ^person.id and l.type == :personal and l.is_active) ->
        {:error, :already_invited}

      true ->
        {:ok, email}
    end
  end

  defp reserve_address(author, person, email, delivery, opts) do
    InviteLinks.personal_invite_link_changeset(%{company_id: person.company_id, author_id: author.id, person_id: person.id})
    |> Ecto.Changeset.change(invited_email: email, delivery: delivery, preserve_person: Keyword.get(opts, :preserve_person, false))
    |> Ecto.Changeset.unique_constraint(:invited_email, name: :invite_links_pending_email_index)
    |> Repo.insert(mode: :savepoint, log: false)
    |> case do
      {:error, %{errors: [invited_email: _]}} -> {:error, :already_invited}
      result -> result
    end
  end

  # Reserving the address may have waited for another invitation to be accepted.
  # Look up the account and membership only after that transaction has committed.
  defp bind_recipient(link) do
    account = People.get_account_by_email(link.invited_email)

    cond do
      is_nil(account) ->
        {:ok, link}

      Repo.exists?(from p in Person, where: p.company_id == ^link.company_id and p.account_id == ^account.id) ->
        {:error, :already_member}

      true ->
        link |> Ecto.Changeset.change(intended_account_id: account.id) |> Repo.update()
    end
  end

  # Expiry prevents acceptance but leaves the invitation available for resend or cancellation.
  def pending?(%Person{id: id}) do
    Repo.exists?(from l in pending(), where: l.person_id == ^id)
  end

  def pending_person_ids_query, do: from(l in pending(), select: l.person_id)

  def pending_person_ids(person_ids) do
    from(l in pending_person_ids_query(), where: l.person_id in ^person_ids)
    |> Repo.all()
    |> MapSet.new()
  end

  def reserved?(company_id, account) do
    email = Account.normalize_email(account.email)

    Repo.exists?(
      from l in pending(),
        where: l.company_id == ^company_id,
        where: l.invited_email == ^email or l.intended_account_id == ^account.id
    )
  end

  def resend(link, delivery) when delivery in [:manual, :email] do
    with_pending(link, fn current, person ->
      if Person.active?(person) and Account.normalize_email(person.email) == current.invited_email and intended_account_matches?(current) do
        InviteLinks.refresh_personal_invite_link(current, delivery)
      else
        {:error, :recipient_changed}
      end
    end)
  end

  def cancel(link) do
    with_pending(link, fn current, person ->
      # Imported and restored people can already own work that cascades on deletion.
      if current.preserve_person do
        with {:ok, _} <- Repo.delete(current) do
          Repo.update(Person.changeset(person, %{suspended: true, suspended_at: DateTime.utc_now(:second)}))
        end
      else
        Repo.delete(person)
      end
    end)
  end

  defp intended_account_matches?(%{intended_account_id: nil}), do: true

  defp intended_account_matches?(%{intended_account_id: id, invited_email: email}) do
    match?(%Account{id: ^id}, People.get_account_by_email(email))
  end

  defp with_pending(%InviteLink{} = link, action) do
    Repo.transact(fn ->
      with {:ok, current, person} <- lock_pending(link) do
        action.(current, person)
      end
    end)
  end

  @doc "Locks a pending invitation and its person in the caller's transaction. Expired links remain pending."
  def lock_pending(%InviteLink{} = link) do
    query =
      from [l, p] in pending(),
        where: l.id == ^link.id and l.token == ^link.token,
        select: {l, p},
        lock: "FOR UPDATE"

    case Repo.one(query, log: false) do
      {current, person} when current.invited_email == link.invited_email -> {:ok, current, person}
      _ -> {:error, :not_pending}
    end
  end

  defp pending do
    from l in InviteLink,
      join: p in assoc(l, :person),
      where: l.type == :personal and l.is_active and not is_nil(l.invited_email),
      where: l.company_id == p.company_id and is_nil(p.account_id)
  end
end
