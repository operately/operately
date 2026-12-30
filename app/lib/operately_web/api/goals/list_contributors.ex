defmodule OperatelyWeb.Api.Goals.ListContributors do
  @moduledoc """
  Lists a goal's contributors.
  """

  use TurboConnect.Query
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Goals

  inputs do
    field :goal_id, :id, null: false
  end

  outputs do
    field? :contributors, list_of(:person), null: true
  end

  def call(conn, inputs) do
    contribs = Goals.list_goal_contributors(inputs.goal_id, requester: me(conn))
    {:ok, %{contributors: Serializer.serialize(contribs, level: :full)}}
  end
end
