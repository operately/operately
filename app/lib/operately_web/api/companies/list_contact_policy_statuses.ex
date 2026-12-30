defmodule OperatelyWeb.Api.Companies.ListContactPolicyStatuses do
  use TurboConnect.Query
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Companies.{Company, ContactPolicy, Permissions}
  alias OperatelyWeb.Paths

  outputs do
    field :members, list_of(:contact_policy_member_status), null: false
  end

  def call(conn, _inputs) do
    with {:ok, person} <- find_me(conn),
         {:ok, company} <- Company.get(person, id: person.company_id),
         {:ok, :allowed} <- Permissions.check(company.request_info.access_level, :can_edit_details, company_read_only: company_read_only(conn)) do
      members = company |> ContactPolicy.list_member_statuses() |> Enum.map(&serialize/1)
      {:ok, %{members: members}}
    end
  end

  defp serialize({person, missing_types}) do
    %{id: Paths.person_id(person), full_name: person.full_name, avatar_url: person.avatar_url, missing_types: missing_types}
  end
end
