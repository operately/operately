defmodule OperatelyWeb.Api.Goals.ListDiscussions do
  @moduledoc """
  Lists published goal discussions. Set include_my_drafts to also include your drafts and scheduled discussions.
  """

  use TurboConnect.Query

  alias OperatelyWeb.Api.Goals.SharedMultiSteps, as: Steps
  alias OperatelyWeb.Api.Serializer

  inputs do
    field :goal_id, :id, null: false
    field? :include_my_drafts, :boolean, null: false, default: false
  end

  outputs do
    field :discussions, list_of(:discussion), null: false
  end

  def call(conn, inputs) do
    conn
    |> Steps.start_transaction()
    |> Steps.find_goal(inputs.goal_id)
    |> Steps.check_permissions(:can_view)
    |> Steps.get_discussions(inputs[:include_my_drafts])
    |> Steps.commit()
    |> Steps.respond(fn changes ->
      %{discussions: Serializer.serialize(changes.discussions)}
    end)
  end
end
