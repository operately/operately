defmodule Operately.Data.Change073PopulateTasksOrderingState do
  import Ecto.Query, only: [from: 2]
  alias Operately.Repo
  alias __MODULE__.{Milestone, Task}

  @batch_size 250

  def run do
    Repo.transaction(fn ->
      from(m in Milestone,
        left_join: t in Task,
        on: t.milestone_id == m.id,
        where: is_nil(m.tasks_ordering_state) or m.tasks_ordering_state == [],
        order_by: [asc: m.id, asc: t.inserted_at],
        select: {m.id, struct(t, [:id, :name])}
      )
      |> Repo.all()
      |> Enum.chunk_by(fn {milestone_id, _task} -> milestone_id end)
      |> Enum.map(&milestone_ordering/1)
      |> Enum.chunk_every(@batch_size)
      |> Enum.each(&update_orderings/1)
    end)
  end

  defp milestone_ordering([{milestone_id, _task} | _rest] = rows) do
    task_ids = for {_, task} <- rows, not is_nil(task), do: OperatelyWeb.Paths.task_id(task)
    {milestone_id, task_ids}
  end

  defp update_orderings(batch) do
    values =
      batch
      |> Enum.with_index(1)
      |> Enum.map_join(", ", fn {_, index} -> "($#{2 * index - 1}::uuid, $#{2 * index}::text[])" end)

    params = Enum.flat_map(batch, fn {milestone_id, task_ids} -> [Ecto.UUID.dump!(milestone_id), task_ids] end)

    Repo.query!(
      """
      UPDATE project_milestones AS milestone
      SET tasks_ordering_state = batch.task_ids
      FROM (VALUES #{values}) AS batch(milestone_id, task_ids)
      WHERE milestone.id = batch.milestone_id
        AND (milestone.tasks_ordering_state IS NULL OR milestone.tasks_ordering_state = ARRAY[]::text[])
      """,
      params
    )
  end

  defmodule Milestone do
    use Operately.Schema

    schema "project_milestones" do
      field :tasks_ordering_state, {:array, :string}
    end
  end

  defmodule Task do
    use Operately.Schema

    schema "tasks" do
      field :milestone_id, :binary_id
      field :name, :string
      field :inserted_at, :naive_datetime
    end
  end
end
