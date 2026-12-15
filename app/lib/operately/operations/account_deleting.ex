defmodule Operately.Operations.AccountDeleting do
  import Ecto.Query

  alias Ecto.Multi
  alias Operately.Access.Binding
  alias Operately.Companies.Company
  alias Operately.People.Account
  alias Operately.People.AccountToken
  alias Operately.People.ApiToken
  alias Operately.People.CliAuthSession
  alias Operately.People.Person
  alias Operately.Operations.AccountSiteAdminUpdating
  alias Operately.Repo
  alias Operately.Search.IndexUpdates

  @deleted_account_name "Deleted Account"
  @deleted_person_name "Deleted User"
  @deleted_domain "operately.invalid"

  def run(%Account{} = account) do
    account = Repo.preload(account, :people)

    with :ok <- AccountSiteAdminUpdating.ensure_can_remove_site_admin(account),
         :ok <- ensure_not_last_owner(account) do
      Multi.new()
      |> anonymize_people(account.people)
      |> anonymize_account(account)
      |> Multi.delete_all(:account_tokens, AccountToken.account_and_contexts_query(account, :all))
      |> Multi.delete_all(:cli_auth_sessions, from(s in CliAuthSession, where: s.account_id == ^account.id))
      |> Multi.delete_all(:api_tokens, api_tokens_query(account.id))
      |> Repo.transaction()
      |> Repo.extract_result(:account)
    end
  end

  defp ensure_not_last_owner(%Account{} = account) do
    ensure_not_last_owner(account.id, owned_company_ids(account))
  end

  defp ensure_not_last_owner(_account_id, []), do: :ok

  defp ensure_not_last_owner(account_id, company_ids) do
    companies = load_companies_with_contexts(company_ids)
    context_ids = Enum.map(companies, fn {_name, context_id} -> context_id end)
    owner_account_ids_by_context = load_owner_account_ids(context_ids)

    blocking_companies =
      companies
      |> Enum.reduce([], fn {name, context_id}, acc ->
        owner_account_ids = Map.get(owner_account_ids_by_context, context_id, [])

        if owner_account_ids != [] and Enum.all?(owner_account_ids, &(&1 == account_id)) do
          [name | acc]
        else
          acc
        end
      end)
      |> Enum.uniq()
      |> Enum.reverse()

    if blocking_companies == [] do
      :ok
    else
      {:error, {:last_owner, blocking_companies}}
    end
  end

  defp load_companies_with_contexts(company_ids) do
    query =
      from(company in Company,
        join: context in assoc(company, :access_context),
        select: {company.id, {company.name, context.id}}
      )

    companies_by_id =
      query
      |> where([company], company.id in ^company_ids)
      |> Repo.all()
      |> Map.new()

    Enum.map(company_ids, fn company_id ->
      case Map.fetch(companies_by_id, company_id) do
        {:ok, company} -> company
        :error -> raise Ecto.NoResultsError, queryable: where(query, [company], company.id == ^company_id)
      end
    end)
  end

  defp load_owner_account_ids(context_ids) do
    from(person in Person,
      join: membership in assoc(person, :access_group_memberships),
      join: group in assoc(membership, :group),
      join: binding in assoc(group, :bindings),
      where: binding.context_id in ^context_ids and binding.access_level == ^Binding.full_access() and is_nil(person.suspended_at),
      distinct: true,
      select: {binding.context_id, person.account_id}
    )
    |> Repo.all()
    |> Enum.group_by(fn {context_id, _account_id} -> context_id end, fn {_context_id, account_id} -> account_id end)
  end

  defp active_person?(person) do
    person.suspended != true and is_nil(person.suspended_at)
  end

  defp owned_company_ids(%Account{} = account) do
    account.people
    |> Enum.filter(&active_person?/1)
    |> Enum.map(& &1.company_id)
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
  end

  defp anonymize_people(multi, people) do
    Enum.reduce(people, multi, fn person, multi ->
      multi
      |> IndexUpdates.delete({:search_person, person.id}, "person", person.id)
      |> Multi.update({:person, person.id}, person_changeset(person))
    end)
  end

  defp anonymize_account(multi, account) do
    Multi.update(multi, :account, account_changeset(account))
  end

  defp person_changeset(person) do
    Ecto.Changeset.change(person,
      full_name: @deleted_person_name,
      title: nil,
      avatar_url: nil,
      email: deleted_person_email(person.id),
      timezone: nil,
      language: nil,
      description: nil,
      suspended: true,
      suspended_at: DateTime.utc_now() |> DateTime.truncate(:second),
      avatar_blob_id: nil
    )
    |> Operately.Blobs.Attachments.track(nil)
  end

  defp account_changeset(account) do
    Ecto.Changeset.change(account,
      full_name: @deleted_account_name,
      email: deleted_account_email(account.id),
      hashed_password: nil,
      site_admin: false,
      deleted_at: DateTime.utc_now()
    )
  end

  defp api_tokens_query(account_id) do
    from(t in ApiToken,
      join: p in assoc(t, :person),
      where: p.account_id == ^account_id
    )
  end

  defp deleted_account_email(account_id) do
    "deleted+account-#{account_id}@#{@deleted_domain}"
  end

  defp deleted_person_email(person_id) do
    "deleted+person-#{person_id}@#{@deleted_domain}"
  end
end
