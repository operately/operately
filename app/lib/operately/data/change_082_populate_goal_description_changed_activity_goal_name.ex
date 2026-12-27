defmodule Operately.Data.Change082PopulateGoalDescriptionChangedActivityGoalName do
  import Ecto.Query, only: [from: 2]

  alias Ecto.Changeset
  alias Operately.Repo
  alias __MODULE__.{Goal, Activity}

  def run do
    activities =
      from(a in Activity, where: a.action == "goal_description_changed")
      |> Repo.all()
      |> Enum.reject(&has_goal_name?/1)

    goal_names =
      activities
      |> Enum.map(&goal_id/1)
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()
      |> fetch_goal_names()

    Enum.each(activities, &update_activity(&1, goal_names))
  end

  defp has_goal_name?(%{content: content}) do
    Map.has_key?(content, "goal_name") or Map.has_key?(content, :goal_name)
  end

  defp goal_id(%{content: content}) do
    case content["goal_id"] || content[:goal_id] do
      nil -> nil
      id -> Ecto.UUID.cast!(id)
    end
  end

  defp fetch_goal_names([]), do: %{}

  defp fetch_goal_names(ids) do
    from(g in Goal, where: g.id in ^ids, select: {g.id, g.name})
    |> Repo.all()
    |> Map.new()
  end

  defp update_activity(activity, goal_names) do
    goal_name = Map.get(goal_names, goal_id(activity))

    activity.content
    |> Map.put("goal_name", goal_name)
    |> persist(activity)
  end

  defp persist(new_content, activity) do
    if new_content != activity.content do
      activity
      |> Changeset.change(%{content: new_content})
      |> Repo.update!()
    else
      :ok
    end
  end

  defmodule Goal do
    use Operately.Schema

    schema "goals" do
      field :name, :string
    end
  end

  defmodule Activity do
    use Operately.Schema

    schema "activities" do
      field :action, :string
      field :content, :map
    end
  end
end
