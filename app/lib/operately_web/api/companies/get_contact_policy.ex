defmodule OperatelyWeb.Api.Companies.GetContactPolicy do
  use TurboConnect.Query
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Companies.ContactPolicy

  outputs do
    field :required_types, list_of(:profile_contact_method_type), null: false
    field :missing_types, list_of(:profile_contact_method_type), null: false
  end

  def call(conn, _inputs) do
    with {:ok, person} <- find_me(conn),
         {:ok, company} <- find_company(conn) do
      {:ok, ContactPolicy.for_person(company, person)}
    end
  end
end
