defmodule OperatelyWeb.Api.Companies.RestoreMember do
  @moduledoc """
  Restores a suspended company member.
  """

  use TurboConnect.Mutation
  use OperatelyWeb.Api.EndpointHelpers
  require Logger

  alias Operately.I18n.ValidationErrors

  alias Operately.Billing.EnforceLimits
  alias Operately.Billing.EnforceLimits.LimitError
  alias Operately.Operations.CompanyMemberRestoring
  alias Operately.Companies.Company
  alias Operately.Companies.Permissions
  alias Operately.People.Person

  inputs do
    field :person_id, :id, null: false
  end

  def call(conn, inputs) do
    with(
      {:ok, me} <- find_me(conn),
      {:ok, company} <- get_company(conn),
      {:ok, person} <- find_person(conn, inputs.person_id),
      {:ok, :allowed} <- authorize(company, person, company_read_only(conn)),
      {:ok, _} <- execute(me, person, company)
    ) do
      {:ok, %{}}
    else
      {:error, %LimitError{} = error} -> EnforceLimits.to_api_error(error)
      {:error, :forbidden} -> {:error, :forbidden}
      {:error, :not_found} -> {:error, :not_found}
      {:error, reason} when reason in [:already_invited, :already_member] ->
        {:error, :bad_request, ValidationErrors.member(:email, "has already been taken"), %{field: "email"}}

      {:error, :invalid_recipient} ->
        {:error, :bad_request, ValidationErrors.member(:email, "is invalid"), %{field: "email"}}

      {:error, reason} ->
        category = if is_atom(reason), do: reason, else: :unexpected_error
        Logger.error("Member restoration failed: #{category}")
        {:error, :internal_server_error}
    end
  end

  defp authorize(company, person, company_read_only) do
    if company.id == person.company_id do
      Permissions.check(company.request_info.access_level, :can_restore_members, company_read_only: company_read_only)
    else
      {:error, :forbidden}
    end
  end

  defp get_company(conn) do
    Company.get(me(conn), id: me(conn).company_id)
  end

  defp find_person(conn, person_id) do
    Person.get(me(conn), id: person_id)
  end

  defp execute(me, person, company) do
    CompanyMemberRestoring.run(me, company, person)
  end
end
