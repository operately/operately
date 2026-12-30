defmodule OperatelyWeb.Api.Companies.UpdateContactPolicy do
  use TurboConnect.Mutation
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Companies.{Company, ContactPolicy, Permissions}

  inputs do
    field :required_types, list_of(:profile_contact_method_type), null: false
  end

  outputs do
    field :required_types, list_of(:profile_contact_method_type), null: false
    field :missing_types, list_of(:profile_contact_method_type), null: false
  end

  def call(conn, %{required_types: required_types}) do
    with {:ok, person} <- find_me(conn),
         {:ok, company} <- Company.get(person, id: person.company_id),
         {:ok, :allowed} <- Permissions.check(company.request_info.access_level, :can_edit_details, company_read_only: company_read_only(conn)),
         {:ok, company} <- ContactPolicy.update(company, required_types) do
      {:ok, ContactPolicy.for_person(company, person)}
    end
  end
end
