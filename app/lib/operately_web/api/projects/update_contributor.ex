defmodule OperatelyWeb.Api.Projects.UpdateContributor do
  @moduledoc """
  Updates a project contributor's details and permissions.
  """

  use TurboConnect.Mutation
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Projects.{Contributor, Permissions, Project}
  alias Operately.Operations.ProjectContributorEdited
  alias Operately.Access.Binding
  alias Operately.People

  inputs do
    field :contrib_id, :id, null: false
    field? :person_id, :id, null: true

    field? :responsibility, :string, null: true
    field? :permissions, :access_options, null: true
    field? :role, :project_contributor_role, null: true
  end

  outputs do
    field :contributor, :project_contributor, null: false
  end

  def call(conn, inputs) do
    Action.new()
    |> run(:me, fn -> find_me(conn) end)
    |> run(:attrs, fn -> parse_inputs(inputs) end)
    |> run(:contrib, fn ctx -> Contributor.get(ctx.me, id: ctx.attrs[:contrib_id], opts: [preload: :person]) end)
    |> run(:project, fn ctx -> Project.get(ctx.me, id: ctx.contrib.project_id, company_id: ctx.me.company_id) end)
    |> run(:check_permissions, fn ctx -> Permissions.check(ctx.contrib.request_info.access_level, :can_edit, company_read_only: company_read_only(conn)) end)
    |> run(:company_member, fn ctx -> validate_company_member(ctx.project, ctx.attrs[:person_id] || ctx.contrib.person_id) end)
    |> run(:contrib_access_level, fn ctx -> get_person_current_access_level(ctx.contrib.person, ctx.contrib.project_id) end)
    |> run(:replacement_access_level, fn ctx -> get_replacement_current_access_level(ctx.contrib, ctx.attrs) end)
    |> run(:change_plan, fn ctx -> {:ok, ProjectContributorEdited.plan(ctx.contrib, ctx.attrs)} end)
    |> run(:authorize_change, fn ctx -> authorize_change(ctx.contrib.request_info.access_level, [ctx.contrib_access_level, ctx.replacement_access_level], ctx.change_plan) end)
    |> run(:operation, fn ctx -> ProjectContributorEdited.run(ctx.me, ctx.contrib, ctx.attrs, ctx.change_plan) end)
    |> run(:serialized, fn ctx -> {:ok, %{contributor: Serializer.serialize(ctx.operation)}} end)
    |> respond()
  end

  defp respond(result) do
    case result do
      {:ok, ctx} -> {:ok, ctx.serialized}
      {:error, :attrs, _} -> {:error, :bad_request}
      {:error, :contrib, _} -> {:error, :not_found}
      {:error, :project, _} -> {:error, :not_found}
      {:error, :contrib_project, _} -> {:error, :internal_server_error}
      {:error, :check_permissions, _} -> {:error, :forbidden}
      {:error, :company_member, _} -> {:error, :bad_request}
      {:error, :authorize_change, _} -> {:error, :forbidden}
      {:error, :operation, _} -> {:error, :internal_server_error}
      _ -> {:error, :internal_server_error}
    end
  end

  defp parse_inputs(inputs) do
    if inputs[:permissions] do
      {:ok, %{inputs | permissions: Binding.from_atom(inputs.permissions)}}
    else
      {:ok, inputs}
    end
  end

  defp validate_company_member(project, person_id) do
    case People.validate_active_company_members(project.company_id, [person_id]) do
      :ok -> {:ok, :valid}
      error -> error
    end
  end

  defp get_person_current_access_level(person, project_id) do
    access_level = case Project.get(person, id: project_id) do
      {:ok, project} -> project.request_info.access_level
      {:error, _} -> Binding.no_access()
    end

    {:ok, access_level}
  end

  defp authorize_change(caller_access_level, current_access_levels, plan) do
    required_level =
      if plan.granted_role in [:champion, :reviewer] do
        Binding.full_access()
      else
        plan.granted_access_level
      end

    if Enum.all?([required_level | current_access_levels], &(caller_access_level >= &1)) do
      {:ok, :allowed}
    else
      {:error, :forbidden}
    end
  end

  defp get_replacement_current_access_level(contributor, attrs) do
    if attrs[:person_id] && attrs.person_id != contributor.person_id do
      person = People.get_person!(attrs.person_id)
      get_person_current_access_level(person, contributor.project_id)
    else
      {:ok, Binding.no_access()}
    end
  end
end
