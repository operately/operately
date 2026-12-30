defmodule Operately.InviteLinks.InvitationVerification do
  @moduledoc """
  Verifies the recipient of a personal invitation. Signed-in accounts and Google
  callbacks must come from the authenticated server context, never request fields.
  """

  import Ecto.Query
  alias Operately.{AccountRestrictions, InviteLinks, Repo}
  alias Operately.InviteLinks.{InvitationCode, PersonalInvitation}
  alias Operately.People.{Account, Person}
  alias OperatelyEmail.Mailers.BaseMailer

  def send_code(link) do
    with_recipient(link, fn current, _person, account ->
      cond do
        not is_nil(account) -> {:error, :sign_in_required}
        delivery_mode() != :email -> {:error, :delivery_unavailable}
        true -> InvitationCode.deliver(current)
      end
    end)
  end

  @doc """
  Runs the join callback with the locked invitation, person and verified account.
  Call this at the transaction boundary so failed attempts persist. Returning
  {:error, reason} from the callback rolls back the account and code consumption.
  """
  def with_identity(link, proof, join) do
    with_recipient(link, fn current, person, account ->
      with {:ok, identity} <- authenticate(current, person, account, proof) do
        InvitationCode.invalidate(current)

        case join.(current, person, identity) do
          {:ok, result} -> {:ok, result}
          {:error, reason} -> Repo.rollback(reason)
        end
      end
    end)
  end

  defp with_recipient(%{invited_email: nil}, _action), do: {:error, :not_pending}

  defp with_recipient(link, action) do
    Repo.transaction(fn ->
      # Match the account-first lock order of personal invite joins and password setup.
      account = Repo.one(from(a in Account, where: a.email == ^link.invited_email, lock: "FOR UPDATE"), with_deleted: true)

      with {:ok, current, person} <- PersonalInvitation.lock_pending(link),
           {:ok, _} <- InviteLinks.validate_personal_invite_link(current),
           :ok <- validate_recipient(current, person, account) do
        action.(current, person, account)
      end
    end)
    |> case do
      {:ok, result} -> result
      {:error, reason} -> {:error, reason}
    end
  end

  defp validate_recipient(link, person, account) do
    cond do
      not Person.active?(person) or Account.normalize_email(person.email) != link.invited_email ->
        {:error, :recipient_changed}

      not is_nil(link.intended_account_id) and (is_nil(account) or account.id != link.intended_account_id) ->
        {:error, :recipient_changed}

      is_nil(account) ->
        # An account may have been created while we waited for the invitation.
        if Repo.exists?(from(a in Account, where: a.email == ^link.invited_email), with_deleted: true), do: {:error, :sign_in_required}, else: :ok

      Account.deleted?(account) ->
        {:error, :forbidden}

      true ->
        AccountRestrictions.check_access(account)
    end
  end

  defp authenticate(_link, _person, %Account{} = account, {:signed_in, %Account{} = session}) do
    if session.id == account.id and session.credential_version == account.credential_version do
      {:ok, account}
    else
      {:error, :wrong_account}
    end
  end

  # Imports currently have a password and no explicit placeholder marker.
  # A missing first login never authorizes replacing an existing credential.
  defp authenticate(_link, _person, %Account{}, {:password, _, _}), do: {:error, :sign_in_required}

  defp authenticate(link, person, nil, {:password, password, code}) do
    case delivery_mode() do
      :email ->
        with :ok <- InvitationCode.verify(link, code) do
          create_account(link, person, password, :verified)
        end

      :manual ->
        create_account(link, person, password, :unverified)

      :unavailable ->
        {:error, :delivery_unavailable}
    end
  end

  defp authenticate(link, person, account, {:google, auth}) do
    with :ok <- verify_google(auth, link.invited_email) do
      case account do
        nil ->
          # Guarantee that the random credential meets the signup character rules.
          password = Base.url_encode64(:crypto.strong_rand_bytes(32)) <> "Aa1"
          create_account(link, person, password, :verified)

        %Account{confirmed_at: nil} ->
          account |> Account.confirm_changeset() |> Repo.update()

        %Account{} ->
          {:ok, account}
      end
    end
  end

  defp authenticate(_, _, _, _), do: {:error, :invalid_identity}

  # A stale cache or unreadable provider must never enable password setup without a code.
  defp delivery_mode do
    settings = Operately.SystemSettings.Cache.refresh()

    cond do
      BaseMailer.email_delivery_configured?() -> :email
      match?(%{email_config: %{provider: provider}} when not is_nil(provider), settings) -> :unavailable
      true -> :manual
    end
  rescue
    _ -> :unavailable
  end

  defp verify_google(%Ueberauth.Auth{provider: :google, strategy: Ueberauth.Strategy.Google} = auth, invited_email) do
    with true <- Application.get_env(:operately, :allow_login_with_google, false),
         %{email: email} when is_binary(email) <- auth.info,
         %{raw_info: %{user: %{"email" => ^email, "email_verified" => verified}}} when verified in [true, "true"] <- auth.extra,
         true <- Account.normalize_email(email) == invited_email do
      :ok
    else
      _ -> {:error, :invalid_identity}
    end
  end

  defp verify_google(_, _), do: {:error, :invalid_identity}

  defp create_account(link, person, password, confirmation) do
    changeset = Account.signup_changeset(%{email: link.invited_email, full_name: person.full_name, password: password})
    changeset = if confirmation == :verified, do: Account.confirm_changeset(changeset), else: changeset

    case Account.create_signup(changeset, %{signup_kind: :invitation}) do
      {:ok, account} -> {:ok, account}
      {:error, :account, changeset, _} -> Repo.rollback(changeset)
      {:error, _, _, _} -> Repo.rollback(:account_creation_failed)
    end
  end
end
