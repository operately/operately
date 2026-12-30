defmodule OperatelyWeb.Api.Projects.UpdateCheckIn do
  @moduledoc """
  Updates an existing project check-in's status and/or description.
  """

  use Gettext, backend: OperatelyWeb.Gettext
  use TurboConnect.Mutation
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Projects
  alias Operately.Projects.Permissions
  alias Operately.Operations.ProjectCheckInEdit

  inputs do
    field :check_in_id, :id, null: false
    field :status, :project_check_in_status, null: false
    field :description, :json, null: false
    field? :state, :check_in_state, null: true
    field? :scheduled_at, :datetime, null: true
    field? :send_notifications_to_everyone, :boolean, null: true
    field? :subscriber_ids, list_of(:id), null: true
  end

  outputs do
    field :check_in, :project_check_in, null: false
  end

  def call(conn, inputs) do
    Action.new()
    |> run(:me, fn -> find_me(conn) end)
    |> run(:attrs, fn -> parse_inputs(inputs) end)
    |> run(:check_in, fn ctx -> Projects.get_check_in_with_access_level(inputs.check_in_id, ctx.me.id) end)
    |> run(:check_draft_access, fn ctx -> check_draft_access(ctx.check_in, ctx.me) end)
    |> run(:check_permissions, fn ctx -> Permissions.check(ctx.check_in.requester_access_level, :can_edit, company_read_only: company_read_only(conn)) end)
    |> run(:operation, fn ctx -> ProjectCheckInEdit.run(ctx.me, ctx.check_in, ctx.attrs) end)
    |> run(:serialized, fn ctx -> {:ok, %{check_in: Serializer.serialize(ctx.operation, level: :essential)}} end)
    |> respond()
  end

  defp respond(result) do
    case result do
      {:ok, ctx} -> {:ok, ctx.serialized}
      {:error, :attrs, _} -> {:error, :bad_request}
      {:error, :check_in, _} -> {:error, :not_found}
      {:error, :check_draft_access, _} -> {:error, :not_found}
      {:error, :check_permissions, _} -> {:error, :forbidden}
      {:error, :operation, %{error: :scheduled_at_must_be_in_the_future}} ->
        {:error, :bad_request, gettext("Scheduled time must be in the future")}
      {:error, :operation, %{error: :not_found}} -> {:error, :not_found}
      {:error, :operation, _} -> {:error, :internal_server_error}
      _ -> {:error, :internal_server_error}
    end
  end

  defp parse_inputs(inputs) do
    {:ok,
     %{
       status: inputs.status,
       description: inputs.description,
       state: inputs[:state],
       scheduled_at: inputs[:scheduled_at],
       send_to_everyone: inputs[:send_notifications_to_everyone],
       subscriber_ids: inputs[:subscriber_ids]
     }}
  end
end
