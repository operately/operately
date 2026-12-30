defmodule OperatelyWeb.Api.Companies.GetProfilePolicySettings do
  use TurboConnect.Query
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Companies.{Company, Permissions, ProfilePolicy}
  alias OperatelyWeb.Paths

  outputs do
    field :require_manager, :boolean, null: false
    field :require_profile_picture, :boolean, null: false
    field :members, list_of(:profile_policy_member_status), null: false
  end

  def call(conn, _inputs) do
    with {:ok, person} <- find_me(conn),
         {:ok, company} <- Company.get(person, id: person.company_id),
         {:ok, :allowed} <- Permissions.check(company.request_info.access_level, :can_edit_details, company_read_only: company_read_only(conn)) do
      members = company |> ProfilePolicy.member_statuses() |> Enum.map(&serialize(&1, company.top_level_member_ids))

      {:ok, %{require_manager: company.require_manager, require_profile_picture: company.require_profile_picture, members: members}}
    end
  end

  defp serialize({person, missing_requirements}, top_level_ids) do
    %{
      id: Paths.person_id(person),
      full_name: person.full_name,
      avatar_url: person.avatar_url,
      top_level: person.id in top_level_ids,
      missing_requirements: missing_requirements
    }
  end
end
