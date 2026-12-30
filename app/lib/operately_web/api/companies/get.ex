defmodule OperatelyWeb.Api.Companies.Get do
  @moduledoc """
  Retrieves a company by ID with optional related data.
  """

  use TurboConnect.Query
  use OperatelyWeb.Api.EndpointHelpers

  alias OperatelyWeb.Api.Serializer
  alias Operately.Companies.Company
  alias Operately.Groups.Group
  alias Operately.Access.Binding

  require Logger

  inputs do
    field? :include_permissions, :boolean, null: false
    field? :include_people, :boolean, null: false
    field? :include_admins, :boolean, null: false
    field? :include_owners, :boolean, null: false
    field? :include_general_space, :boolean, null: false
    field? :include_members_access_levels, :boolean, null: false
  end

  outputs do
    field :company, :company, null: false
  end

  def call(conn, inputs) do
    with {:ok, company} <- find_company(conn) do
      company_read_only = company_read_only(conn)

      Company.get(me(conn), id: company.id, opts: [
        required_access_level: Binding.minimal_access()
      ])
      |> apply_hooks(inputs, company_read_only)
      |> case do
        {:ok, company} -> {:ok, serialize(company)}
        {:error, :not_found} -> {:error, :not_found}
        e -> internal_server_error(e)
      end
    else
      {:error, :not_found} -> {:error, :not_found}
    end
  end

  defp apply_hooks({:error, _} = error, _inputs, _company_read_only), do: error

  defp apply_hooks({:ok, company}, inputs, company_read_only) do
    access_level = company.request_info.access_level

    cond do
      access_level >= Binding.view_access() ->
        {:ok, run_after_load_hooks(company, full_hooks(inputs, company_read_only))}

      access_level >= Binding.minimal_access() ->
        {:ok, run_after_load_hooks(company, minimal_hooks(inputs, company_read_only))}

      true ->
        {:error, :not_found}
    end
  end

  defp run_after_load_hooks(company, hooks) do
    Enum.reduce(hooks, company, fn hook, acc -> hook.(acc) end)
  end

  defp full_hooks(inputs, company_read_only) do
    Inputs.parse_includes(inputs,
      include_people: &Company.load_people/1,
      include_admins: &Company.load_admins/1,
      include_owners: &Company.load_owners/1,
      include_permissions: &Company.load_permissions(&1, company_read_only),
      include_general_space: &load_general_space/1,
      include_members_access_levels: &Company.preload_members_access_level/1
    )
  end

  defp load_general_space(%Company{company_space_id: nil} = company) do
    Map.put(company, :general_space, nil)
  end

  defp load_general_space(%Company{} = company) do
    case Group.get(:system, id: company.company_space_id, opts: [preload: [:default_task_board]]) do
      {:ok, space} ->
        space = Map.put(space, :company, company)
        Map.put(company, :general_space, space)

      {:error, :not_found} ->
        Map.put(company, :general_space, nil)

      e ->
        Logger.error("Failed to load general space for company #{company.id}: #{inspect(e)}")
        Map.put(company, :general_space, nil)
    end
  end

  defp minimal_hooks(inputs, company_read_only) do
    Inputs.parse_includes(inputs,
      include_permissions: &Company.load_permissions(&1, company_read_only)
    )
  end

  defp internal_server_error(e) do
    Logger.error("Failed to get company: #{inspect(e)}")
    {:error, :internal_server_error}
  end

  defp serialize(company) do
    %{company: Serializer.serialize(company, level: :full)}
  end
end
