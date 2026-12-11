defmodule Operately.Companies.ContactPolicy do
  import Ecto.Query, only: [from: 2]

  alias Operately.Companies.Company
  alias Operately.People
  alias Operately.People.Person
  alias Operately.Repo

  def for_person(%Company{required_contact_method_types: required_types}, %Person{type: :human} = person) do
    shared_types = for %{type: type, visibility: :company} <- person.contact_methods, into: MapSet.new(), do: type
    missing_types = Enum.reject(required_types, &MapSet.member?(shared_types, &1))

    %{required_types: required_types, missing_types: missing_types}
  end

  def for_person(%Company{}, %Person{}), do: %{required_types: [], missing_types: []}

  def list_member_statuses(%Company{required_contact_method_types: []}), do: []

  def list_member_statuses(%Company{} = company) do
    from(person in People.active_internal_members_query(company.id),
      order_by: [person.full_name, person.id],
      select: struct(person, [:id, :full_name, :avatar_url, :contact_methods])
    )
    |> Repo.all()
    |> Enum.map(fn person -> {person, for_person(company, person).missing_types} end)
  end

  def update(%Company{} = company, required_types) do
    company
    |> Ecto.Changeset.change(required_contact_method_types: Enum.uniq(required_types))
    |> Repo.update()
  end
end
