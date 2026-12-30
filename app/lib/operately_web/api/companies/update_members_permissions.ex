defmodule OperatelyWeb.Api.Companies.UpdateMembersPermissions do
  @moduledoc """
  Updates permissions for multiple company members.
  """

  use TurboConnect.Mutation
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Companies.Company
  alias Operately.Companies.Permissions
  alias Operately.Operations.CompanyMembersPermissionsEditing
  alias Operately.Access.Binding
  alias Operately.People

  inputs do
    field :members, list_of(:edit_company_member_permissions_input), null: false
  end

  outputs do
    field :success, :boolean, null: false
  end

  def call(conn, inputs) do
    me = find_me(conn) |> unwrap()
    company = Company.get(me, id: me.company_id) |> unwrap()

    person_ids = Enum.map(inputs.members, & &1.id)
    :ok = authorize(company, person_ids, company_read_only(conn))

    members = parse_members(inputs.members)
    :ok = validate_access_levels(company, members)
    :ok = validate_company_members(company, person_ids)

    {:ok, _} = CompanyMembersPermissionsEditing.run(me, members)
    {:ok, %{success: true}}
  catch
    {:error, :invalid_company_member} -> {:error, :bad_request}
    {:error, :forbidden} -> {:error, :forbidden}
    {:error, :not_found} -> {:error, :not_found}
    {:error, _} -> {:error, :internal_server_error}
  end

  defp authorize(company, person_ids, company_read_only) do
    case Permissions.check_member_action(company, :can_edit_members_access_levels, person_ids, company_read_only: company_read_only) do
      {:ok, :allowed} -> :ok
      {:error, _} -> throw {:error, :forbidden}
    end
  end

  defp validate_access_levels(company, members) do
    caller_access_level = company.request_info.access_level

    Enum.each(members, fn member ->
      if member.access_level > caller_access_level do
        throw {:error, :forbidden}
      end
    end)

    :ok
  end

  defp validate_company_members(company, person_ids) do
    case People.validate_active_company_members(company.id, person_ids) do
      :ok -> :ok
      error -> throw error
    end
  end

  defp parse_members(members) do
    Enum.map(members, fn member ->
      %{member | access_level: Binding.from_atom(member.access_level)}
    end)
  end

  defp unwrap({:ok, value}), do: value
  defp unwrap({:error, :not_found}), do: throw {:error, :not_found}
  defp unwrap({:error, _}), do: throw {:error, :internal_server_error}
end
