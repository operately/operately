defmodule Operately.Data.Change077EnhanceTaskDueDateUpdatingActivities do
  import Ecto.Query, only: [from: 2]

  alias Operately.Repo
  alias __MODULE__.{Activity, Task}

  def run do
    activities =
      from(a in Activity, where: a.action == "task_due_date_updating")
      |> Repo.all()

    task_names =
      activities
      |> Enum.map(&task_id/1)
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()
      |> fetch_task_names()

    Enum.each(activities, &update_activity(&1, task_names))
  end

  defp task_id(%{content: content}) do
    case content["task_id"] do
      nil -> nil
      id -> Ecto.UUID.cast!(id)
    end
  end

  defp fetch_task_names([]), do: %{}

  defp fetch_task_names(ids) do
    from(t in Task, where: t.id in ^ids, select: {t.id, t.name})
    |> Repo.all()
    |> Map.new()
  end

  defp update_activity(activity, task_names) do
    task_name = Map.get(task_names, task_id(activity))
    new_content = Map.put(activity.content, "task_name", task_name)

    {:ok, _updated} =
      activity
      |> Ecto.Changeset.change(%{content: new_content})
      |> Repo.update()
  end

  defmodule Activity do
    use Operately.Schema

    schema "activities" do
      field :action, :string
      field :content, :map

      timestamps()
    end
  end

  defmodule Task do
    use Operately.Schema

    schema "tasks" do
      field :name, :string
    end
  end
end
