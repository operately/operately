defmodule OperatelyWeb.Api.Spaces.DeleteMember do
  @moduledoc """
  Removes a member from a space.
  """

  use TurboConnect.Mutation
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Groups
  alias Operately.Groups.Permissions
  alias Operately.Operations.GroupMemberRemoving

  inputs do
    field :space_id, :id, null: false
    field :member_id, :id, null: false
  end

  def call(conn, inputs) do
    Action.new()
    |> run(:me, fn -> find_me(conn) end)
    |> run(:space, fn ctx -> Groups.get_group_with_access_level(inputs.space_id, ctx.me.id) end)
    |> run(:check_permissions, fn ctx -> Permissions.check(ctx.space.requester_access_level, :has_full_access, company_read_only: company_read_only(conn)) end)
    |> run(:operation, fn ctx -> GroupMemberRemoving.run(ctx.me, ctx.space, inputs.member_id) end)
    |> respond()
  end

  def respond(result) do
    case result do
      {:ok, _} -> {:ok, %{}}
      {:error, :space_id, _} -> {:error, :bad_request}
      {:error, :member_id, _} -> {:error, :bad_request}
      {:error, :space, _} -> {:error, :not_found}
      {:error, :check_permissions, _} -> {:error, :forbidden}
      {:error, :operation, _} -> {:error, :internal_server_error}
      _ -> {:error, :internal_server_error}
    end
  end
end
