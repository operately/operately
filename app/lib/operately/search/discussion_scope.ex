defmodule Operately.Search.DiscussionScope do
  @moduledoc "Resolves the current owner and access context for searchable discussions."

  import Ecto.Query

  alias Operately.Access.Context
  alias Operately.Groups.Group
  alias Operately.Messages.Message

  def query(owner \\ :any) do
    board_join = if owner == :space, do: :inner, else: :left
    project_join = if owner == :project, do: :inner, else: :left

    from(message in Message, as: :discussion)
    |> join(board_join, [discussion: message], board in assoc(message, :messages_board), as: :board)
    |> join(project_join, [discussion: message], project in assoc(message, :project), as: :project)
    |> join(:inner, [board: board, project: project], space in Group,
      on: space.id == coalesce(project.group_id, board.space_id),
      as: :space
    )
    |> join(:inner, [board: board, project: project, space: space], context in Context,
      on: context.project_id == project.id or (not is_nil(board.id) and context.group_id == space.id),
      as: :context
    )
    |> where([project: project, space: space], is_nil(space.deleted_at) and is_nil(project.deleted_at))
  end
end
