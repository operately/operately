defmodule OperatelyWeb.Api.Projects.MoveToSpace do
  @moduledoc """
  Moves a project to a different space.
  """

  use TurboConnect.Mutation
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Groups
  alias Operately.Projects
  alias Operately.Projects.Permissions
  alias Operately.Operations.ProjectSpaceMoving

  inputs do
    field :project_id, :id, null: false
    field :space_id, :id, null: false
  end

  def call(conn, inputs) do
    Action.new()
    |> run(:me, fn -> find_me(conn) end)
    |> run(:project, fn ctx -> Projects.get_project_with_access_level(inputs.project_id, ctx.me.id) end)
    |> run(:project_permissions, fn ctx -> Permissions.check(ctx.project.requester_access_level, :has_full_access, company_read_only: company_read_only(conn)) end)
    |> run(:space_access_level, fn ctx -> {:ok, Groups.get_access_level(inputs.space_id, ctx.me.id)} end)
    |> run(:space_permissions, fn ctx -> Groups.Permissions.check(ctx.space_access_level, :can_view, company_read_only: company_read_only(conn)) end)
    |> run(:operation, fn ctx -> ProjectSpaceMoving.run(ctx.me, ctx.project, inputs.space_id) end)
    |> respond()
  end

  defp respond(result) do
    case result do
      {:ok, _} -> {:ok, %{}}
      {:error, :project_id, _} -> {:error, :bad_request}
      {:error, :space_id, _} -> {:error, :bad_request}
      {:error, :project, _} -> {:error, :not_found}
      {:error, :project_permissions, _} -> {:error, :forbidden}
      {:error, :space_permissions, _} -> {:error, :not_found}
      {:error, :operation, _} -> {:error, :internal_server_error}
      _ -> {:error, :internal_server_error}
    end
  end
end
