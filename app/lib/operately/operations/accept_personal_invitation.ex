defmodule Operately.Operations.AcceptPersonalInvitation do
  @moduledoc """
  Accepts one private invitation on an explicit Join action. Use only server-authenticated
  accounts and Google identities. Issue sessions after commit.

  See docs/personal-invitations.md#security-guarantees before changing sign-in or password setup.
  """

  import Ecto.Query
  alias Operately.{AccountRestrictions, Activities, InviteLinks, Repo}
  alias Operately.InviteLinks.PersonalInvitation
  alias Operately.People.{Account, Person}

  def run(link, proof, context \\ %{})
  def run(%{invited_email: nil}, _proof, _context), do: {:error, :not_pending}

  def run(link, proof, context) do
    Repo.transact(fn ->
      # Use the same lock order as existing sign-in and password setup.
      account = Repo.one(from(a in Account, where: a.email == ^link.invited_email, lock: "FOR UPDATE"), with_deleted: true)

      with {:ok, current, person} <- PersonalInvitation.lock_pending(link),
           {:ok, _} <- InviteLinks.validate_personal_invite_link(current),
           :ok <- check_recipient(current, person, account),
           {:ok, account} <- authenticate(current, person, account, proof, context),
           {:ok, account} <- mark_first_login(account),
           {:ok, person} <- Repo.update(Person.changeset(person, %{account_id: account.id, email: account.email})),
           {:ok, _} <- InviteLinks.revoke_invite_link(current),
           :ok <- record_join(person) do
        {:ok, %{account: account, person: person}}
      end
    end)
  end

  defp check_recipient(link, person, account) do
    cond do
      link.delivery not in [:manual, :email] or is_nil(link.expires_at) -> {:error, :not_pending}
      not Person.active?(person) or Account.normalize_email(person.email) != link.invited_email -> {:error, :recipient_changed}
      link.intended_account_id && (is_nil(account) or account.id != link.intended_account_id) -> {:error, :recipient_changed}
      is_nil(account) -> :ok
      Account.deleted?(account) -> {:error, :forbidden}
      true -> AccountRestrictions.check_access(account)
    end
  end

  defp authenticate(_, _, %Account{} = account, {:signed_in, %Account{} = session}, _context) do
    if session.id == account.id and session.credential_version == account.credential_version, do: {:ok, account}, else: {:error, :wrong_account}
  end

  defp authenticate(_, _, nil, {:signed_in, %Account{}}, _context), do: {:error, :wrong_account}
  defp authenticate(_, _, %Account{}, {:password, _}, _context), do: {:error, :sign_in_required}

  defp authenticate(link, person, nil, {:password, password}, context) do
    with :ok <- check_login_enabled(:allow_login_with_email) do
      create_account(link, person, password, link.delivery == :manual, context)
    end
  end

  defp authenticate(link, person, account, {:google, auth}, context) do
    with {:ok, proof} <- google_proof(link, auth), do: authenticate(link, person, account, proof, context)
  end

  defp authenticate(link, person, account, {:verified_google, email, expected}, context) when email == link.invited_email do
    with :ok <- check_login_enabled(:allow_login_with_google),
         true <- account_identity(account) == expected do
      case account do
        nil -> create_account(link, person, Base.url_encode64(:crypto.strong_rand_bytes(32)) <> "Aa1", false, context)
        %Account{password_only: true} -> {:error, :forbidden}
        %Account{} -> {:ok, account}
      end
    else
      _ -> {:error, :forbidden}
    end
  end

  defp authenticate(_, _, _, _, _), do: {:error, :invalid_identity}

  # Store only the verified identity across the approval step, never OAuth credentials.
  def google_proof(link, %Ueberauth.Auth{provider: :google, strategy: Ueberauth.Strategy.Google} = auth) do
    with :ok <- check_login_enabled(:allow_login_with_google),
         %{email: email} when is_binary(email) <- auth.info,
         %{raw_info: %{user: %{"email" => ^email, "email_verified" => verified}}} when verified in [true, "true"] <- auth.extra,
         true <- Account.normalize_email(email) == link.invited_email,
         account <- Operately.People.get_account_by_email(link.invited_email),
         false <- match?(%Account{password_only: true}, account) do
      {:ok, {:verified_google, link.invited_email, account_identity(account)}}
    else
      {:error, :forbidden} = error -> error
      true -> {:error, :forbidden}
      _ -> {:error, :invalid_identity}
    end
  end

  def google_proof(_, _), do: {:error, :invalid_identity}

  defp account_identity(nil), do: nil
  defp account_identity(account), do: {account.id, account.credential_version}

  defp check_login_enabled(setting) do
    if Application.get_env(:operately, setting, false), do: :ok, else: {:error, :forbidden}
  end

  defp create_account(link, person, password, password_only, context) do
    changeset = Account.signup_changeset(%{email: link.invited_email, full_name: person.full_name, password: password})
    changeset = if password_only, do: Ecto.Changeset.change(changeset, password_only: true), else: Account.confirm_changeset(changeset)

    case Account.create_signup(changeset, Map.put(context, :signup_kind, :invitation)) do
      {:ok, account} -> {:ok, account}
      {:error, :account, changeset, _} -> {:error, changeset}
      {:error, _, _, _} -> {:error, :account_creation_failed}
    end
  end

  # The legacy first-login helper also revokes invitations in other companies.
  defp mark_first_login(%Account{first_login_at: nil} = account) do
    account |> Ecto.Changeset.change(first_login_at: DateTime.utc_now(:second)) |> Repo.update()
  end

  defp mark_first_login(account), do: {:ok, account}

  defp record_join(person) do
    Ecto.Multi.new()
    |> Activities.insert_sync(person.id, :company_member_joined, fn _ -> %{company_id: person.company_id, person_id: person.id} end, include_notification: false)
    |> Repo.transaction()
    |> case do
      {:ok, _} -> :ok
      {:error, _, reason, _} -> {:error, reason}
    end
  end
end
