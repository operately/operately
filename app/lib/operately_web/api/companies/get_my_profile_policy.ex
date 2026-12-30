defmodule OperatelyWeb.Api.Companies.GetMyProfilePolicy do
  use TurboConnect.Query
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Companies.ProfilePolicy

  outputs do
    field :missing_requirements, list_of(:profile_policy_requirement), null: false
  end

  def call(conn, _inputs) do
    with {:ok, person} <- find_me(conn),
         {:ok, company} <- find_company(conn) do
      {:ok, %{missing_requirements: ProfilePolicy.missing_for_person(company, person)}}
    end
  end
end
