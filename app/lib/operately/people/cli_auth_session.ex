defmodule Operately.People.CliAuthSession do
  use Gettext, backend: OperatelyWeb.Gettext
  use Operately.Schema

  import Ecto.Query, warn: false

  alias Operately.{InviteLinks, People}
  alias Operately.People.{Account, ApiToken, CliAuthSession}
  alias Operately.Repo

  @valid_auth_methods [:password, :google, :email_code]
  @valid_intents [:login, :signup]
  @valid_statuses [:pending, :authenticated, :failed, :consumed]
  @token_prefix "opbs_"
  @token_rand_size 32
  @token_ttl_seconds 10 * 60
  @poll_interval_ms 1_000
  @no_companies_reason "no_companies"
  @existing_account_reason "existing_account"

  schema "cli_auth_sessions" do
    belongs_to :account, Account

    field :token_hash, :binary
    field :auth_method, Ecto.Enum, values: @valid_auth_methods
    field :intent, Ecto.Enum, values: @valid_intents
    field :status, Ecto.Enum, values: @valid_statuses
    field :failure_reason, :string
    field :expires_at, :utc_datetime

    timestamps()
  end

  def changeset(session, attrs) do
    attrs =
      cond do
        Map.has_key?(attrs, :intent) ->
          attrs

        Map.has_key?(attrs, "intent") ->
          attrs

        session.intent ->
          attrs

        true ->
          Map.put(attrs, :intent, :login)
      end

    session
    |> cast(attrs, [:account_id, :token_hash, :auth_method, :intent, :status, :failure_reason, :expires_at])
    |> validate_required([:token_hash, :auth_method, :intent, :status, :expires_at])
    |> assoc_constraint(:account)
    |> unique_constraint(:token_hash)
  end

  def create_authenticated_session(%Account{} = account, auth_method \\ :password, intent \\ :login)
      when auth_method in @valid_auth_methods and intent in @valid_intents do
    {raw_token, token_hash} = build_bootstrap_token()

    Operately.AccountRestrictions.with_access(account, fn ->
      with {:ok, _account} <- People.mark_account_first_login(account) do
        %CliAuthSession{}
        |> changeset(%{
          account_id: account.id,
          token_hash: token_hash,
          auth_method: auth_method,
          intent: intent,
          status: :authenticated,
          expires_at: expires_at()
        })
        |> Repo.insert()
      end
    end)
    |> case do
      {:ok, session} -> {:ok, session, raw_token}
      {:error, changeset} -> {:error, changeset}
    end
  end

  def create_pending_google_session(intent \\ :login) when intent in @valid_intents do
    {raw_token, token_hash} = build_bootstrap_token()

    %CliAuthSession{}
    |> changeset(%{
      token_hash: token_hash,
      auth_method: :google,
      intent: intent,
      status: :pending,
      expires_at: expires_at()
    })
    |> Repo.insert()
    |> case do
      {:ok, session} -> {:ok, session, raw_token}
      {:error, changeset} -> {:error, changeset}
    end
  end

  def get_by_id(id) when is_binary(id) do
    with {:ok, id} <- Ecto.UUID.cast(id) do
      Repo.get(CliAuthSession, id)
    else
      :error -> nil
    end
  end

  def get_by_id(_), do: nil

  def authenticate(raw_token) when is_binary(raw_token) do
    raw_token = String.trim(raw_token)

    if raw_token == "" do
      {:error, :unauthorized}
    else
      token_hash = ApiToken.hash_token(raw_token)

      from(s in CliAuthSession,
        left_join: a in assoc(s, :account),
        where: s.token_hash == ^token_hash and is_nil(a.deleted_at),
        preload: [account: a]
      )
      |> Repo.one()
      |> case do
        nil -> {:error, :unauthorized}
        session -> {:ok, session}
      end
    end
  end

  def authenticate(_), do: {:error, :unauthorized}

  def pending_google?(%CliAuthSession{auth_method: :google, status: :pending} = session), do: not expired?(session)
  def pending_google?(_), do: false

  def fail_google_auth(session, reason) do
    with_pending_google(session, fn current ->
      current |> changeset(%{status: :failed, failure_reason: reason}) |> Repo.update()
    end)
  end

  def approve_google_auth(session, identity, invite_token) do
    case approve(session, identity, invite_token) do
      # An optional invitation can fail independently of Google authentication.
      # Retry without it after the failed join transaction has rolled back.
      {:error, :invite_rejected} -> approve_google_auth(session, identity, nil)
      {:error, :invite_missing} -> fail_google_auth(session, "invite_rejected")
      {:error, :forbidden} -> fail_google_auth(session, "forbidden")
      {:error, :identity_changed} -> fail_google_auth(session, "identity_changed")
      result -> result
    end
  end

  defp approve(session, identity, invite_token) do
    with_pending_google(session, fn current ->
      with :ok <- check_approval(identity),
           {:ok, account} <- resolve_and_join(identity, invite_token),
           {:ok, _account} <- People.mark_account_first_login(account) do
        current
        |> changeset(%{account_id: account.id, status: :authenticated})
        |> Repo.update()
      end
    end)
  end

  defp resolve_and_join(%{invitation_proof: proof} = identity, token) do
    with {:ok, link} <- InviteLinks.get_personal_invite_link_by_token(token),
         {:ok, %{account: account}} <- Operately.Operations.AcceptPersonalInvitation.run(link, proof, identity.analytics_context) do
      Operately.Analytics.on_login(account, identity.analytics_context)
      {:ok, account}
    else
      _ -> {:error, :invite_missing}
    end
  end

  defp resolve_and_join(identity, token) do
    with {:ok, account} <- resolve_identity(identity),
         :ok <- join_google_invitation(account, token), do: {:ok, account}
  end

  defp check_approval(%{account_id: nil}), do: :ok

  defp check_approval(identity) do
    with {:ok, account} <- Operately.AccountRestrictions.lock_access(identity.account_id) do
      if account.credential_version == identity[:credential_version], do: :ok, else: {:error, :forbidden}
    end
  end

  defp resolve_identity(%{account_id: expected_id} = attrs) do
    case People.find_or_create_google_account(attrs) do
      {:ok, account, source} when account.id == expected_id or (is_nil(expected_id) and source == :created) ->
        Operately.Analytics.on_login(account, attrs.analytics_context)
        {:ok, account}

      {:error, :forbidden} ->
        {:error, :forbidden}

      _ ->
        {:error, :identity_changed}
    end
  end

  defp with_pending_google(session, fun) do
    Repo.transact(fn ->
      with {:ok, current} <- Repo.Locking.lock_for_update(Repo, session) do
        if pending_google?(current), do: fun.(current), else: {:error, :unavailable}
      end
    end)
  end

  defp join_google_invitation(_account, nil), do: :ok

  defp join_google_invitation(account, token) do
    with {:ok, account} <- Repo.Locking.lock_for_update(Repo, account) do
      case InviteLinks.join_company_via_invite_link(account, token) do
        {:ok, _person} -> :ok
        {:error, :invite_token_not_found} -> {:error, :invite_missing}
        {:error, _reason} -> {:error, :invite_rejected}
      end
    end
  end

  def eligible_companies(%Account{} = account) do
    Operately.People.list_active_companies(account)
  end

  def poll_interval_ms, do: @poll_interval_ms
  def no_companies_message,
    do:
      gettext("This account is not a member of any companies. Use `operately auth create-company` to create one or `operately auth join` to join an existing company.")
  def existing_account_message, do: gettext("An account already exists for this Google account. Use `operately auth login` or `operately auth join` instead.")
  def expired_message, do: gettext("This authentication session has expired. Please start again from the CLI.")
  def no_companies_reason, do: @no_companies_reason
  def existing_account_reason, do: @existing_account_reason

  def failure_message(%CliAuthSession{} = session) do
    case session.failure_reason do
      "invite_rejected" -> gettext("This invite link is no longer valid")
      "denied" -> gettext("CLI access denied. You can close this window.")
      @no_companies_reason -> no_companies_message()
      @existing_account_reason -> existing_account_message()
      _ -> gettext("Authentication failed. Please try again from the CLI.")
    end
  end

  def signup?(%CliAuthSession{intent: :signup}), do: true
  def signup?(_), do: false

  def expired?(%CliAuthSession{} = session) do
    DateTime.compare(session.expires_at, DateTime.utc_now() |> DateTime.truncate(:second)) != :gt
  end

  def expired?(_), do: true

  def consumed?(%CliAuthSession{status: :consumed}), do: true
  def consumed?(_), do: false

  def no_companies?(%CliAuthSession{status: :failed, failure_reason: @no_companies_reason}), do: true
  def no_companies?(_), do: false

  def existing_account?(%CliAuthSession{status: :failed, failure_reason: @existing_account_reason}), do: true
  def existing_account?(_), do: false

  defp build_bootstrap_token do
    raw_token =
      @token_prefix <>
        (:crypto.strong_rand_bytes(@token_rand_size)
         |> Base.url_encode64(padding: false))

    {raw_token, ApiToken.hash_token(raw_token)}
  end

  defp expires_at do
    DateTime.utc_now()
    |> DateTime.truncate(:second)
    |> DateTime.add(@token_ttl_seconds, :second)
  end
end
