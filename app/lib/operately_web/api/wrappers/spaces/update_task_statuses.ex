defmodule OperatelyWeb.Api.Wrappers.Spaces.UpdateTaskStatuses do
  @moduledoc """
  Updates task statuses on the selected board, or the space’s default board when board_id is omitted.
  """

  use TurboConnect.Mutation
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Groups.Group, as: Space

  inputs do
    field :space_id, :id, null: false
    field? :board_id, :id, null: true
    field :task_statuses, list_of(:task_status), null: false
    field? :deleted_status_replacements, list_of(:deleted_status_replacement), null: true
  end

  outputs do
    field :board_id, :id, null: false
    field :success, :boolean, null: false
  end

  def call(conn, inputs) do
    with {:ok, space} <- Space.get(me(conn), id: inputs.space_id),
         {:ok, board} <- OperatelyWeb.Api.Tasks.BoardScope.resolve(me(conn), space, inputs[:board_id]) do
      OperatelyWeb.Api.Tasks.UpdateBoardStatuses.call(conn, Map.put(inputs, :board_id, board.id))
    else
      {:error, {:bad_request, message, details}} -> {:error, :bad_request, message, details}
      error -> error
    end
  end
end
