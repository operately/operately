defmodule Operately.Companies.ProfilePolicy do
  import Ecto.Query, only: [from: 2]

  alias Operately.Companies.Company
  alias Operately.People
  alias Operately.People.Person
  alias Operately.Repo

  def missing_for_person(%Company{} = company, %Person{type: :human} = person) do
    has_manager =
      company.require_manager and not is_nil(person.manager_id) and
        Repo.exists?(from(manager in People.active_internal_members_query(company.id), where: manager.id == ^person.manager_id))

    missing_requirements(company, person, has_manager)
  end

  def missing_for_person(%Company{}, %Person{}), do: []

  def member_statuses(%Company{} = company) do
    members =
      Repo.all(
        from(member in People.active_internal_members_query(company.id),
          order_by: [member.full_name, member.id],
          select: struct(member, [:id, :full_name, :avatar_url, :manager_id])
        )
      )

    member_ids = MapSet.new(members, & &1.id)
    Enum.map(members, fn member -> {member, missing_requirements(company, member, MapSet.member?(member_ids, member.manager_id))} end)
  end

  def update(%Company{} = company, attrs) do
    attrs =
      case attrs do
        %{top_level_member_ids: ids} -> %{attrs | top_level_member_ids: Enum.uniq(ids)}
        _ -> attrs
      end

    if valid_top_level_members?(company, Map.get(attrs, :top_level_member_ids, [])) do
      company
      |> Ecto.Changeset.change(attrs)
      |> Repo.update()
    else
      {:error, :bad_request}
    end
  end

  defp valid_top_level_members?(_company, []), do: true

  defp valid_top_level_members?(company, ids) do
    count = Repo.aggregate(from(member in People.active_internal_members_query(company.id), where: member.id in ^ids), :count)
    count == length(ids)
  end

  defp missing_requirements(company, person, has_manager) do
    [
      {:manager, company.require_manager and not (has_manager or person.id in company.top_level_member_ids)},
      {:profile_picture, company.require_profile_picture and person.avatar_url in [nil, ""]}
    ]
    |> Enum.flat_map(fn {requirement, missing} -> if missing, do: [requirement], else: [] end)
  end
end
