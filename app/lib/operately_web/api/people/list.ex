defmodule OperatelyWeb.Api.People.List do
  @moduledoc """
  Lists people in the company.
  """

  use TurboConnect.Query
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Companies.Company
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
    opts = [after_load: [&Company.load_permissions(&1, company_read_only(conn))]]

    people =
      case Company.get(person, id: person.company_id, opts: opts) do
        {:ok, company} -> load_people(company, inputs)
        {:error, :not_found} -> []
      end

    {:ok, %{people: Serializer.serialize(people, level: :full)}}
  end

  defp load_people(company, inputs) do
    from(p in Person,
      where: p.company_id == ^company.id,
      order_by: [asc: p.full_name]
    )
    |> filter_by_suspended_status(!!inputs[:include_suspended], !!inputs[:only_suspended])
    |> include_account(inputs[:include_account])
    |> include_manager(inputs[:include_manager])
    |> include_invite_link(company.permissions.can_invite_members and inputs[:include_invite_link])
    |> Repo.all()
    |> include_company_access_levels(company.id, inputs[:include_company_access_levels])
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

  defp include_account(q, true) do
    pending_ids = Operately.InviteLinks.PersonalInvitation.pending_person_ids_query()
    from(p in q, preload: [:account], select_merge: %{pending_invitation: p.id in subquery(pending_ids)})
  end

  defp include_account(q, _), do: q

  defp include_company_access_levels(people, company_id, true) do
    Company.load_company_access_levels(people, company_id)
  end

  defp include_company_access_levels(people, _company_id, _), do: people
end
