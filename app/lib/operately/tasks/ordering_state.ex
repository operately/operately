defmodule Operately.Tasks.OrderingState do
  @moduledoc """
  Manages the ordering of tasks within a milestone using a simple list of short task IDs.
  """

  use Gettext, backend: OperatelyWeb.Gettext
  import Ecto.Query, only: [order_by: 2]

  alias Operately.Repo
  alias Operately.Tasks.Task
  alias OperatelyWeb.Api.Helpers
  alias OperatelyWeb.Paths

  def load(nil), do: initialize()
  def load(list) when is_list(list), do: list
  def load(_), do: initialize()

  def initialize do
    []
  end

  def active_task_ids(milestone) do
    active_ids =
      Ecto.assoc(milestone, :tasks)
      |> order_by(^Task.creation_order())
      |> Repo.all()
      |> Enum.filter(&active_task?/1)
      |> Enum.map(&Paths.task_id/1)

    ids_by_short_id = Map.new(active_ids, &{Helpers.id_without_comments(&1), &1})

    saved_ids =
      milestone.tasks_ordering_state
      |> load()
      |> Enum.filter(&is_binary/1)
      |> Enum.map(&Map.get(ids_by_short_id, Helpers.id_without_comments(&1)))
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()

    saved_ids ++ (active_ids -- saved_ids)
  end

  def active_task?(%Task{task_status: %{closed: true}}), do: false
  def active_task?(%Task{closed_at: closed_at}) when not is_nil(closed_at), do: false
  def active_task?(%Task{status: status}) when status in ["done", "canceled"], do: false
  def active_task?(%Task{}), do: true

  @doc """
  Moves `id` to `index` in an already-encoded ID list.

  The id is removed if present, then inserted at `index`, clamped to the end of
  the remaining list. Used by project and template list-reorder operations; the
  client sends `{task_id, milestone_id, index}` and the server applies this to
  `tasks_ordering_state`.

  Returns `{:ok, ids}` or `{:error, {:validation, message}}` when `index` is negative.
  """
  def move_id(ids, id, index) when is_list(ids) and is_binary(id) and is_integer(index) and index >= 0 do
    remaining_ids = Enum.reject(ids, &(&1 == id))
    destination_index = min(index, length(remaining_ids))
    {:ok, List.insert_at(remaining_ids, destination_index, id)}
  end

  def move_id(_ids, _id, _index), do: {:error, {:validation, gettext("Task index must be zero or greater")}}

  def add_task(ordering_state, task, index \\ nil) do
    task_short_id = Paths.task_id(task)

    # Remove task if it already exists to avoid duplicates
    ordering_state = List.delete(ordering_state, task_short_id)

    # Insert at the specified index, or at the end if no index provided
    case index do
      nil -> ordering_state ++ [task_short_id]
      idx -> List.insert_at(ordering_state, idx, task_short_id)
    end
  end

  def remove_task(ordering_state, task) do
    task_short_id = Paths.task_id(task)
    List.delete(ordering_state, task_short_id)
  end
end
