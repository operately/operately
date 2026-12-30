defmodule OperatelyWeb.Api.Tasks.List do
  @moduledoc "Lists tasks for a project, a space, or a board. Space-only requests include direct tasks across all space boards. Optional owner and board selectors must match."
  use TurboConnect.Query
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Tasks.Task
  alias OperatelyWeb.Api.Tasks.BoardScope

  inputs do
    field? :project_id, :id, null: true
    field? :space_id, :id, null: true
    field? :board_id, :id, null: true
  end

  outputs do
    field :tasks, list_of(:task), null: false
  end

  def call(conn, inputs) do
    with {:ok, %{owner: owner, board: board}} <- BoardScope.select(me(conn), inputs) do
      preloads = [:assigned_people, subscription_list: [subscriptions: :person]]

      {filters, options} =
        case owner do
          %Operately.Projects.Project{} -> {[project_id: owner.id], [preload: [:milestone | preloads], order_by: Task.creation_order()]}
          %Operately.Groups.Group{} -> {[space_id: owner.id], [preload: preloads]}
        end

      filters = if board, do: Keyword.put(filters, :board_id, board.id), else: filters
      tasks = Task.list(me(conn), filters ++ [opts: options]) |> Task.load_comments_count()
      {:ok, %{tasks: Serializer.serialize(tasks, level: :full)}}
    end
  end
end
