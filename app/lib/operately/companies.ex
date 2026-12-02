defmodule Operately.Companies do
  import Ecto.Query, warn: false

  alias Ecto.Multi
  alias Operately.Repo

  alias Operately.Companies.{AddPersonToGeneralSpace, Company}
  alias Operately.Access.Fetch
  alias Operately.People.Person

  def list_companies do
    Repo.all(from c in Company, order_by: [desc: c.inserted_at])
  end

  def list_admins(company), do: Company.load_admins(company).admins
  def list_owners(company), do: Company.load_owners(company).owners

  def list_companies(account = %Operately.People.Account{}) do
    Repo.all(
      from p in Person.scope_active(Person),
        join: c in assoc(p, :company),
        select: c,
        where: p.account_id == ^account.id
    )
  end

  def list_companies_by_owner(account = %Operately.People.Account{}) do
    Repo.all(
      from p in Person.scope_active(Person),
        join: c in assoc(p, :company),
        select: c,
        join: m in Operately.Access.GroupMembership, on: m.person_id == p.id,
        join: g in Operately.Access.Group, on: g.id == m.group_id,
        join: b in Operately.Access.Binding, on: b.group_id == g.id,
        join: ctx in Operately.Access.Context, on: ctx.id == b.context_id,
        where: p.account_id == ^account.id,
        where: ctx.company_id == c.id and b.access_level == ^Operately.Access.Binding.full_access(),
        distinct: true
    )
  end

  def list_companies_by_billing_manager(account = %Operately.People.Account{}) do
    Repo.all(
      from p in Person.scope_active(Person),
        join: c in assoc(p, :company),
        select: c,
        join: m in Operately.Access.GroupMembership, on: m.person_id == p.id,
        join: g in Operately.Access.Group, on: g.id == m.group_id,
        join: b in Operately.Access.Binding, on: b.group_id == g.id,
        join: ctx in Operately.Access.Context, on: ctx.id == b.context_id,
        where: p.account_id == ^account.id,
        where: ctx.company_id == c.id and b.access_level >= ^Operately.Access.Binding.admin_access(),
        distinct: true
    )
  end

  def count_companies do
    Repo.aggregate(Company, :count, :id)
  end

  def get_company!(id) when is_integer(id) do
    Repo.get_by!(Company, short_id: id)
  end

  def get_company!(id) when is_binary(id) do
    Repo.get_by!(Company, id: id)
  end

  def get_company_by_name(name), do: Repo.get_by(Company, name: name)

  def get_company_space(nil), do: nil

  def get_company_space(company_id) do
    from(c in Company,
      join: g in Operately.Groups.Group,
      on: g.id == c.company_space_id,
      where: c.id == ^company_id,
      select: g
    )
    |> Repo.one()
  end

  def get_company_space!(company_id) do
    from(c in Company,
      join: g in Operately.Groups.Group,
      on: g.id == c.company_space_id,
      where: c.id == ^company_id,
      select: g
    )
    |> Repo.one!()
  end

  def get_company_with_access_level(person_id, id: id) do
    from(c in Company, as: :resource, where: c.id == ^id)
    |> Fetch.get_resource_with_access_level(person_id)
  end

  def get_company_with_access_level(person_id, short_id: short_id) do
    from(c in Company, as: :resource, where: c.short_id == ^short_id)
    |> Fetch.get_resource_with_access_level(person_id)
  end

  def update_company(%Company{} = company, attrs) do
    company
    |> Company.changeset(attrs)
    |> Repo.update()
  end

  def mark_setup_completed(multi, company_id) do
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    Multi.update_all(
      multi,
      :company_setup_completion,
      from(company in Company, where: company.id == ^company_id and not company.setup_completed),
      set: [setup_completed: true, updated_at: now]
    )
  end

  def delete_company(%Company{} = company) do
    Repo.delete(company)
  end

  def change_company(%Company{} = company, attrs \\ %{}) do
    Company.changeset(company, attrs)
  end

  alias Operately.Operations.{
    CompanyAdding,
    CompanyAdminAdding,
    CompanyAdminRemoving,
    CompanyOwnersAdding,
    CompanyOwnerRemoving
  }

  defdelegate create_company(attrs, account), to: CompanyAdding, as: :run
  defdelegate add_admins(admin, people_ids), to: CompanyAdminAdding, as: :run
  defdelegate add_owner(admin, person), to: CompanyOwnersAdding, as: :run
  defdelegate add_owners(admin, person), to: CompanyOwnersAdding, as: :run
  defdelegate remove_admin(admin, person), to: CompanyAdminRemoving, as: :run
  defdelegate remove_owner(admin, person), to: CompanyOwnerRemoving, as: :run

  def get_owner_group(company_id) do
    Operately.Access.get_group(company_id: company_id, tag: :full_access)
  end

  def get_members_group(company_id) do
    Operately.Access.get_group(company_id: company_id, tag: :standard)
  end

  def add_trusted_email_domain(company, domain) do
    company
    |> Company.changeset(%{trusted_email_domains: [domain | company.trusted_email_domains]})
    |> Repo.update()
  end

  def remove_trusted_email_domain(company, domain) do
    company
    |> Company.changeset(%{trusted_email_domains: List.delete(company.trusted_email_domains, domain)})
    |> Repo.update()
  end

  def is_email_allowed?(company, email) do
    domain = String.split(email, "@") |> List.last()
    domain = "@" <> domain
    domain = String.downcase(domain)

    Enum.member?(company.trusted_email_domains, domain)
  end

  def enable_experimental_feature(company, feature) do
    company = Repo.reload(company)
    features = [feature | company.enabled_experimental_features] |> Enum.uniq()

    company
    |> Company.changeset(%{enabled_experimental_features: features})
    |> Repo.update()
  end

  def disable_experimental_feature(company, feature) do
    company = Repo.reload(company)
    features = List.delete(company.enabled_experimental_features, feature)

    company
    |> Company.changeset(%{enabled_experimental_features: features})
    |> Repo.update()
  end

  def has_experimental_feature?(%Company{} = company, feature) do
    features = company.enabled_experimental_features || []
    Enum.member?(features, feature)
  end

  def add_person_to_general_space(%Operately.People.Person{} = person) do
    AddPersonToGeneralSpace.run(person)
  end
end
