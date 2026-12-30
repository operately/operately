defmodule OperatelyWeb.Api.Spaces.Delete do
  @moduledoc """
  Deletes a space.
  """

  use Gettext, backend: OperatelyWeb.Gettext
  use TurboConnect.Mutation
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Groups.{Group, Permissions}

  inputs do
    field :space_id, :id, null: false
  end

  outputs do
    field :space, :space, null: false
  end

  def call(conn, inputs) do
    Action.new()
    |> run(:me, fn -> find_me(conn) end)
    |> run(:space, fn ctx -> Group.get(ctx.me, id: inputs.space_id, opts: [preload: :company]) end)
    |> run(:check_permissions, fn ctx ->
      Permissions.check(ctx.space.request_info.access_level, :has_full_access, company_read_only: company_read_only(conn))
    end)
    |> run(:operation, fn ctx -> Operately.Operations.SpaceDeleting.run(ctx.space) end)
    |> run(:serialized, fn ctx -> {:ok, %{space: Serializer.serialize(ctx.operation)}} end)
    |> respond()
  end

  defp respond(result) do
    case result do
      {:ok, ctx} -> {:ok, ctx.serialized}

      {:error, :space, _} -> {:error, :not_found}

      {:error, :check_permissions, _} -> {:error, :forbidden}

      {:error, :operation, %{error: :cannot_delete_general_space}} ->
        {:error, :bad_request, gettext("You cannot delete the general space")}

      {:error, :operation, _} -> {:error, :internal_server_error}

      _ -> {:error, :internal_server_error}
    end
  end
end
