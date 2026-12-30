defmodule OperatelyWeb.Api.Companies.CreateAdmins do
  @moduledoc """
  Creates admins for a company.
  """

  use TurboConnect.Mutation
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Companies.{Company, Permissions}
  alias Operately.Operations.CompanyAdminAdding
  alias Operately.People

  inputs do
    field :people_ids, list_of(:id), null: false
  end

  def call(conn, inputs) do
    with {:ok, person} <- find_me(conn),
         {:ok, company} <- Company.get(person, id: person.company_id),
         {:ok, :allowed} <- Permissions.check(company.request_info.access_level, :can_manage_admins, company_read_only: company_read_only(conn)),
         :ok <- People.validate_active_company_members(company.id, inputs.people_ids),
         {:ok, _} <- CompanyAdminAdding.run(person, inputs.people_ids) do
      {:ok, %{}}
    else
      {:error, :invalid_company_member} -> {:error, :bad_request}
      {:error, reason} -> {:error, reason}
      {:error, _, _, _} -> {:error, :internal_server_error}
    end
  end
end
