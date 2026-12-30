defmodule Operately.People do
  import Ecto.Query, warn: false

  alias Ecto.Multi
  alias Operately.Repo
  alias Operately.Access
  alias Operately.Billing
  alias Operately.Companies
  alias Operately.Companies.Company
  alias Operately.AccountRestrictions
  alias Operately.People.{Account, AccountToken, ApiToken, ManagerCycle, Person}
  alias Operately.Search.IndexUpdates
  alias Operately.Access.Binding
  alias Operately.Access.Fetch

  @api_token_touch_throttle_seconds 60

  def list_people(company_id) when is_binary(company_id) do
    Repo.all(from p in Person, where: p.company_id == ^company_id and not p.suspended)
  end

  def active_internal_members_query(company_id) do
    from person in Person,
      where: person.company_id == ^company_id and person.type == :human and not person.suspended and is_nil(person.suspended_at)
  end

  def count_accounts do
    Repo.aggregate(Account, :count, :id)
  end

  def list_accounts do
    Repo.all(from a in Account, order_by: [desc: a.inserted_at])
  end

  def get_account!(id), do: Repo.get!(Account, id)
  def get_person(id), do: Repo.get(Person, id)
  def get_person!(id), do: Repo.get!(Person, id)

  def get_person(account = %Account{}, company = %Company{}) do
    Repo.one(from p in Person, where: p.account_id == ^account.id and p.company_id == ^company.id)
  end

  def list_active_companies(account = %Account{}) do
    Repo.all(
      from(c in Company,
        join: p in assoc(c, :people),
        where: p.account_id == ^account.id and p.suspended == false and is_nil(p.suspended_at),
        distinct: c.id
      )
    )
  end

  def get_person!(account = %Account{}, company = %Company{}) do
    Repo.one!(from p in Person, where: p.account_id == ^account.id and p.company_id == ^company.id)
  end

  def get_person_with_access_level(person_id, requester_id) do
    if person_id == requester_id do
      person = Repo.one!(from p in Person, where: p.id == ^person_id)
      person = Person.set_requester_access_level(person, Binding.full_access())
      {:ok, person}
    else
      from(p in Person, as: :resource, where: p.id == ^person_id)
      |> Fetch.get_resource_with_access_level(requester_id)
    end
  end

  def get_person_by_name!(company = %Company{}, name) do
    Repo.one!(from p in Person, where: p.full_name == ^name and p.company_id == ^company.id)
  end

  def get_person_by_email(company, email) do
    Repo.one(from p in Person, where: p.email == ^email and p.company_id == ^company.id)
  end

  def get_account_by_email(email) when is_binary(email) do
    Repo.one(from a in Account, where: a.email == ^email)
  end

  def get_account_by_email_and_password(email, password) when is_binary(email) and is_binary(password) do
    account = Repo.get_by(Operately.People.Account, email: Account.normalize_email(email))
    if Operately.People.Account.valid_password?(account, password), do: account
  end

  @doc """
  Validates that every supplied person belongs to the company and is active.

  Accepts decoded person IDs, ignoring nil entries and duplicates. Returns
  `:ok` or `{:error, :invalid_company_member}` without exposing which ID failed.

  This checks membership independently of the caller's visibility, so guests
  can use it. Callers must authorize the action and destination separately.
  """
  def validate_active_company_members(company_id, person_ids) do
    person_ids = person_ids |> Enum.reject(&is_nil/1) |> Enum.uniq()

    active_count =
      from(p in Person,
        where: p.company_id == ^company_id and p.id in ^person_ids,
        where: p.suspended == false and is_nil(p.suspended_at)
      )
      |> Repo.aggregate(:count)

    if active_count == length(person_ids), do: :ok, else: {:error, :invalid_company_member}
  end

  def account_used?(email) when is_binary(email) do
    Repo.exists?(
      from(a in Account,
        where: a.email == ^email,
        where: not is_nil(a.first_login_at)
      )
    )
  end

  def mark_account_first_login(%Account{} = account) do
    # A caller may still hold an account loaded before another invitation completed.
    Repo.transaction(fn ->
      case Repo.one(from a in Account, where: a.id == ^account.id, lock: "FOR UPDATE") do
        %Account{first_login_at: nil} = current ->
          changeset = Ecto.Changeset.change(current, first_login_at: DateTime.utc_now() |> DateTime.truncate(:second))

          case Repo.update(changeset) do
            {:ok, updated} ->
              Operately.InviteLinks.revoke_personal_invite_links_for_account(updated.id)
              updated

            {:error, changeset} ->
              Repo.rollback(changeset)
          end

        %Account{} = current ->
          current

        nil ->
          Repo.rollback(:not_found)
      end
    end)
  end

  defdelegate insert_person(multi, callback), to: Operately.People.InsertPersonIntoOperation, as: :insert

  def create_person(attrs \\ %{}) do
    company = attrs[:company_id] && Companies.get_company!(attrs[:company_id])
    previous_member_count = company && Billing.active_member_count(company)

    Multi.new()
    |> Multi.insert(:person, Person.changeset(%Person{}, attrs) |> Operately.Blobs.Attachments.track(nil))
    |> Multi.run(:group, fn _, %{person: person} ->
      Access.create_group(%{person_id: person.id})
    end)
    |> Multi.run(:self_membership, fn _, %{person: person, group: group} ->
      Access.create_group_membership(%{group_id: group.id, person_id: person.id})
    end)
    |> Multi.run(:company_membership, fn _, %{person: person} ->
      company_group = Access.get_group(company_id: person.company_id, tag: :standard)
      Access.create_group_membership(%{group_id: company_group.id, person_id: person.id})
    end)
    |> Multi.run(:add_to_general_space, fn _, %{person: person} ->
      Companies.add_person_to_general_space(person)
    end)
    |> IndexUpdates.enqueue(:search_person, "person", fn changes -> changes.person.id end)
    |> Repo.transaction()
    |> case do
      {:ok, %{person: person}} ->
        if company && previous_member_count do
          Billing.maybe_enqueue_near_limit_warning_email(company, :member_count, previous_member_count)
          Billing.maybe_enqueue_limit_reached_email(company, :member_count, previous_member_count)
        end

        {:ok, person}

      {:error, :person, changeset, _} -> {:error, changeset}
      error -> error
    end
  end

  def update_person(%Person{} = person, attrs, editor \\ nil) do
    changeset = Person.changeset(person, attrs)

    try do
      Multi.new()
      |> Multi.update(:person, fn _ ->
        if Map.has_key?(attrs, :preferences) or Map.has_key?(attrs, "preferences") do
          # Embedded preferences are written as a whole, so merge changes into the latest locked row.
          current = Repo.one!(from p in Person, where: p.id == ^person.id, lock: "FOR UPDATE")
          Person.changeset(current, attrs)
        else
          changeset
        end
        |> Operately.Blobs.Attachments.track(editor)
      end)
      |> IndexUpdates.enqueue(:search_person, "person", fn changes -> changes.person.id end)
      |> Repo.transaction()
      |> case do
        {:ok, %{person: person}} -> {:ok, person}
        {:error, :person, changeset, _changes} -> {:error, changeset}
        {:error, _operation, reason, _changes} -> {:error, reason}
      end
    rescue
      e in Postgrex.Error ->
        if ManagerCycle.postgres_cycle_error?(e) do
          {:error, ManagerCycle.add_changeset_error(changeset)}
        else
          reraise e, __STACKTRACE__
        end
    end
  end

  def get_manager(%Person{} = person) do
    if person.manager_id == nil do
      nil
    else
      Repo.get_by(Person, id: person.manager_id)
    end
  end

  def get_reports(%Person{} = person) do
    Repo.all(from p in Person, where: p.manager_id == ^person.id and not p.suspended)
  end

  def get_peers(%Person{} = person) do
    if person.manager_id == nil do
      Repo.all(from p in Person, where: is_nil(p.manager_id) and p.id != ^person.id and not p.suspended and p.company_id == ^person.company_id)
    else
      Repo.all(from p in Person, where: p.manager_id == ^person.manager_id and p.id != ^person.id and not p.suspended and p.company_id == ^person.company_id)
    end
  end

  def change_person(%Person{} = person, attrs \\ %{}) do
    Person.changeset(person, attrs)
  end

  def register_account(attrs) do
    %Account{}
    |> Account.registration_changeset(attrs)
    |> Repo.insert()
  end

  def change_account_registration(%Account{} = account, attrs \\ %{}) do
    Account.registration_changeset(account, attrs, hash_password: false, validate_email: false)
  end

  def change_account_email(account, attrs \\ %{}) do
    Account.email_changeset(account, attrs, validate_email: false)
  end

  def update_theme(%Account{} = account, theme) do
    account
    |> Account.changeset(%{theme: theme})
    |> Repo.update()
  end

  def apply_account_email(account, password, attrs) do
    account
    |> Account.email_changeset(attrs)
    |> Account.validate_current_password(password)
    |> Ecto.Changeset.apply_action(:update)
  end

  def update_account_email(account, token) do
    context = "change:#{account.email}"

    with {:ok, query} <- AccountToken.verify_change_email_token_query(token, context),
         %AccountToken{sent_to: email} <- Repo.one(query),
         {:ok, _} <- Repo.transaction(account_email_multi(account, email, context)) do
      :ok
    else
      _ -> :error
    end
  end

  defp account_email_multi(account, email, context) do
    changeset =
      account
      |> Account.email_changeset(%{email: email})
      |> Account.confirm_changeset()

    Ecto.Multi.new()
    |> Ecto.Multi.update(:account, changeset)
    |> Ecto.Multi.delete_all(:tokens, AccountToken.account_and_contexts_query(account, [context]))
  end

  def change_account_password(account, attrs \\ %{}) do
    Account.password_changeset(account, attrs, hash_password: false)
  end

  def update_account_password(account, password, attrs, session_token \\ nil) do
    changeset =
      account
      |> Account.password_changeset(attrs)
      |> Account.validate_current_password(password)

    Ecto.Multi.new()
    |> Ecto.Multi.run(:access, fn _, _ -> AccountRestrictions.lock_access(account) end)
    |> Ecto.Multi.update(:account, changeset)
    |> Ecto.Multi.delete_all(:tokens, AccountToken.account_and_contexts_query(account, :all))
    |> maybe_insert_session_token(session_token)
    |> Repo.transaction()
    |> case do
      {:ok, %{account: account}} -> {:ok, account}
      {:error, _step, changeset, _} -> {:error, changeset}
    end
  end

  defp maybe_insert_session_token(multi, nil), do: multi
  defp maybe_insert_session_token(multi, session_token), do: Ecto.Multi.insert(multi, :session_token, session_token)

  def create_api_token(%Person{} = person, attrs \\ %{}) when is_map(attrs) do
    raw_token = ApiToken.generate_raw_token()

    changeset =
      ApiToken.changeset(%ApiToken{}, %{
        person_id: person.id,
        name: ApiToken.get_attr(attrs, :name),
        token_hash: ApiToken.hash_token(raw_token),
        read_only: ApiToken.get_attr(attrs, :read_only, true)
      })

    case AccountRestrictions.with_access(person.account_id, fn -> Repo.insert(changeset) end) do
      {:ok, api_token} -> {:ok, api_token, raw_token}
      {:error, changeset} -> {:error, changeset}
    end
  end

  def list_api_tokens(%Person{} = person) do
    Repo.all(
      from(t in ApiToken,
        where: t.person_id == ^person.id,
        order_by: [desc: t.inserted_at, desc: t.id]
      )
    )
  end

  def delete_api_token(%Person{} = person, token_id) when is_binary(token_id) do
    {count, _} =
      from(t in ApiToken, where: t.id == ^token_id and t.person_id == ^person.id)
      |> Repo.delete_all()

    if count == 1 do
      {:ok, :deleted}
    else
      {:error, :not_found}
    end
  end

  def delete_api_token(%Person{}, _), do: {:error, :not_found}

  def set_api_token_read_only(%Person{} = person, token_id, read_only) when is_binary(token_id) and is_boolean(read_only) do
    case Repo.get_by(ApiToken, id: token_id, person_id: person.id) do
      nil ->
        {:error, :not_found}

      token ->
        token
        |> ApiToken.changeset(%{read_only: read_only})
        |> Repo.update()
    end
  end

  def set_api_token_read_only(%Person{}, _token_id, _read_only), do: {:error, :not_found}

  def set_api_token_name(%Person{} = person, token_id, name) when is_binary(token_id) do
    case Repo.get_by(ApiToken, id: token_id, person_id: person.id) do
      nil ->
        {:error, :not_found}

      token ->
        token
        |> ApiToken.changeset(%{name: name})
        |> Repo.update()
    end
  end

  def set_api_token_name(%Person{}, _token_id, _name), do: {:error, :not_found}

  def authenticate_api_token(raw_token) when is_binary(raw_token) do
    raw_token = String.trim(raw_token)

    if raw_token == "" do
      {:error, :unauthorized}
    else
      hash = ApiToken.hash_token(raw_token)

      from(t in ApiToken,
        join: p in assoc(t, :person),
        join: a in assoc(p, :account),
        join: c in assoc(p, :company),
        where: t.token_hash == ^hash and p.suspended == false and is_nil(p.suspended_at) and is_nil(a.deleted_at),
        select: %{token: t, person: p, account: a, company: c}
      )
      |> Repo.one()
      |> case do
        nil -> {:error, :unauthorized}
        auth_context -> {:ok, auth_context}
      end
    end
  end

  def authenticate_api_token(_), do: {:error, :unauthorized}

  def touch_last_used(%ApiToken{} = token) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)
    threshold = DateTime.add(now, -@api_token_touch_throttle_seconds, :second)

    from(t in ApiToken,
      where: t.id == ^token.id and (is_nil(t.last_used_at) or t.last_used_at < ^threshold)
    )
    |> Repo.update_all(set: [last_used_at: now])

    :ok
  end

  def touch_last_used(_), do: :ok

  def generate_account_session_token(account) do
    {token, account_token} = AccountToken.build_session_token(account)
    case AccountRestrictions.with_access(account, fn -> Repo.insert(account_token) end) do
      {:ok, _} -> token
      {:error, reason} -> {:error, reason}
    end
  end

  def get_account_by_session_token(token) do
    {:ok, query} = AccountToken.verify_session_token_query(token)

    Repo.one(query)
  end

  def delete_account_session_token(token) do
    Repo.delete_all(AccountToken.token_and_context_query(token, "session"))
    :ok
  end

  def get_account_by_reset_password_token(token) do
    with {:ok, query} <- AccountToken.verify_email_token_query(token, "reset_password"),
         %Account{} = account <- Repo.one(query) do
      account
    else
      _ -> nil
    end
  end

  def reset_account_password(account, attrs) do
    Ecto.Multi.new()
    |> Ecto.Multi.update(:account, Account.password_changeset(account, attrs))
    |> Ecto.Multi.delete_all(:tokens, AccountToken.account_and_contexts_query(account, :all))
    |> Repo.transaction()
    |> case do
      {:ok, %{account: account}} -> {:ok, account}
      {:error, :account, changeset, _} -> {:error, changeset}
    end
  end

  def reset_account_password(account, attrs, token) do
    Multi.new()
    |> Multi.run(:consume_token, fn _, _ -> consume_reset_password_token(account, token) end)
    |> Multi.run(:account, fn _, _ -> reset_account_password(account, attrs) end)
    |> Repo.transaction()
    |> case do
      {:ok, %{account: account}} -> {:ok, account}
      {:error, _, reason, _} -> {:error, reason}
    end
  end

  defp consume_reset_password_token(account, token) do
    # Serialize all recovery attempts for this account before rechecking the token.
    with {:ok, %Account{password_only: false}} <- AccountRestrictions.lock_access(account),
         {:ok, query} <- AccountToken.verify_email_token_query(token, "reset_password"),
         {1, _} <- query |> where([_token, a], a.id == ^account.id) |> exclude(:select) |> Repo.delete_all() do
      {:ok, :consumed}
    else
      {:error, {:rate_limited, _}} = error -> error
      _ -> {:error, :invalid_token}
    end
  end

  def check_google_auth(nil) do
    if Application.get_env(:operately, :allow_signup_with_google, false), do: :ok, else: {:error, :forbidden}
  end

  def check_google_auth(%Account{password_only: true}), do: {:error, :forbidden}

  def check_google_auth(%Account{} = account) do
    if Application.get_env(:operately, :allow_login_with_google, false), do: AccountRestrictions.check_access(account), else: {:error, :forbidden}
  end

  def find_or_create_google_account(attrs) do
    account = get_account_by_email(attrs.email)

    with :ok <- check_google_auth(account) do
      Operately.People.FetchOrCreateAccountOperation.call(attrs, account)
    end
  end

  def find_or_create_account(attrs) do
    case find_or_create_account_with_source(attrs) do
      {:ok, account, _source} -> {:ok, account}
      error -> error
    end
  end

  def find_or_create_account_with_source(attrs) do
    Operately.People.FetchOrCreateAccountOperation.call(attrs)
  end
end
