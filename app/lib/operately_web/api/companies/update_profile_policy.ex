defmodule OperatelyWeb.Api.Companies.UpdateProfilePolicy do
  use TurboConnect.Mutation
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Companies.{Company, Permissions, ProfilePolicy}

  inputs do
    field? :require_manager, :boolean, null: false
    field? :require_profile_picture, :boolean, null: false
    field? :top_level_member_ids, list_of(:id), null: false
  end

  outputs do
    field :success, :boolean, null: false
  end

  def call(conn, inputs) do
    with {:ok, person} <- find_me(conn),
         {:ok, company} <- Company.get(person, id: person.company_id),
         {:ok, :allowed} <- Permissions.check(company.request_info.access_level, :can_edit_details, company_read_only: company_read_only(conn)),
         {:ok, _company} <- ProfilePolicy.update(company, inputs) do
      {:ok, %{success: true}}
    end
  end
end
