defmodule OperatelyWeb.Api.People.List do
  @moduledoc """
  Lists people in the company.
  """

  use TurboConnect.Query
  use OperatelyWeb.Api.Helpers

  alias Operately.Access.Fetch
  alias Operately.Companies.{Company, Permissions}
  alias Operately.People.Person

  inputs do
    field? :only_suspended, :boolean, null: false

    field? :include_suspended, :boolean, null: false
    field? :include_manager, :boolean, null: false
    field? :include_account, :boolean, null: false
    field? :include_invite_link, :boolean, null: false
    field? :include_company_access_levels, :boolean, null: false
  end

  outputs do
    field :people, list_of(:person), null: false
  end

  def call(conn, inputs) do
    person = me(conn)
    permissions = company_permissions(person, company_read_only(conn))

    people =
      if permissions.can_view do
        load_people(person.company_id, inputs, permissions)
      else
        []
      end

    {:ok, %{people: Serializer.serialize(people, level: :full)}}
  end

  defp company_permissions(person, read_only) do
    from(c in Company, as: :resource, where: c.id == ^person.company_id)
    |> Fetch.get_access_level(person.id)
    |> Permissions.calculate(company_read_only: read_only)
  end

  defp load_people(company_id, inputs, permissions) do
    from(p in Person,
      where: p.company_id == ^company_id,
      order_by: [asc: p.full_name]
    )
    |> filter_by_suspended_status(!!inputs[:include_suspended], !!inputs[:only_suspended])
    |> include_account(inputs[:include_account])
    |> include_manager(inputs[:include_manager])
    |> include_invite_link(permissions.can_invite_members and inputs[:include_invite_link])
    |> Repo.all()
    |> include_company_access_levels(company_id, inputs[:include_company_access_levels])
  end

  defp filter_by_suspended_status(query, include_suspended, only_suspended) do
    cond do
      only_suspended ->
        from(p in query, where: not is_nil(p.suspended_at))
      include_suspended ->
        query
      true ->
        from(p in query, where: is_nil(p.suspended_at))
    end
  end

  defp include_manager(q, true), do: from(p in q, preload: [:manager])
  defp include_manager(q, _), do: q

  defp include_invite_link(q, true), do: from(p in q, preload: [:invite_link])
  defp include_invite_link(q, _), do: q

  defp include_account(q, true), do: from(p in q, preload: [:account])
  defp include_account(q, _), do: q

  defp include_company_access_levels(people, company_id, true) do
    Company.load_company_access_levels(people, company_id)
  end

  defp include_company_access_levels(people, _company_id, _), do: people
end
