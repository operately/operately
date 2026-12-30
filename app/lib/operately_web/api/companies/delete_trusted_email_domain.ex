defmodule OperatelyWeb.Api.Companies.DeleteTrustedEmailDomain do
  @moduledoc """
  Deletes a trusted email domain from a company.
  """

  use TurboConnect.Mutation
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Companies
  alias Operately.Companies.Permissions

  inputs do
    field :company_id, :string, null: false
    field :domain, :string, null: false
  end

  outputs do
    field :company, :company, null: false
  end

  def call(conn, inputs) do
    Action.new()
    |> run(:me, fn -> find_me(conn) end)
    |> run(:id, fn -> OperatelyWeb.Api.Types.CompanyId.decode(inputs.company_id) end)
    |> run(:company, fn ctx -> Companies.get_company_with_access_level(ctx.me.id, short_id: ctx.id) end)
    |> run(:check_permissions, fn ctx -> Permissions.check(ctx.company.requester_access_level, :can_edit_trusted_email_domains, company_read_only: company_read_only(conn)) end)
    |> run(:operation, fn ctx -> Companies.remove_trusted_email_domain(ctx.company, inputs.domain) end)
    |> run(:serialized, fn ctx -> {:ok, %{company: Serializer.serialize(ctx.company)}} end)
    |> respond()
  end

  def respond(result) do
    case result do
      {:ok, ctx} -> {:ok, ctx.serialized}
      {:error, :id, _} -> {:error, :bad_request}
      {:error, :company, _} -> {:error, :not_found}
      {:error, :check_permissions, _} -> {:error, :forbidden}
      {:error, :operation, _} -> {:error, :internal_server_error}
      _ -> {:error, :internal_server_error}
    end
  end
end
