defmodule Operately.Data.Change045UpdateResourceHubActivitiesAccessContext do
  import Ecto.Query, only: [from: 2]

  alias Ecto.Changeset
  alias Operately.Repo
  alias __MODULE__.{Activity, Context}

  def run do
    Repo.transaction(fn ->
      fetch_activities()
      |> update_contexts()
    end)
  end

  defp fetch_activities do
    from(a in Activity, where: not is_nil(a.content["resource_hub_id"]))
    |> Repo.all()
  end

  defp update_contexts([]), do: :ok

  defp update_contexts(activities) do
    activities_with_space_ids = Enum.map(activities, &{&1, space_id!(&1)})
    space_ids = activities_with_space_ids |> Enum.map(fn {_, space_id} -> space_id end) |> Enum.uniq()
    context_ids_by_space = fetch_context_ids_by_space(space_ids)

    Enum.each(activities_with_space_ids, fn {activity, space_id} ->
      activity
      |> Changeset.change(access_context_id: Map.fetch!(context_ids_by_space, space_id))
      |> Repo.update!()
    end)
  end

  defp space_id!(activity) do
    case activity.content["space_id"] do
      nil -> raise ArgumentError, "Activity #{activity.id} has no space ID"
      space_id -> Ecto.UUID.cast!(space_id)
    end
  end

  defp fetch_context_ids_by_space(space_ids) do
    matches_by_space =
      from(c in Context, where: c.group_id in ^space_ids, select: {c.group_id, c.id})
      |> Repo.all()
      |> Enum.group_by(fn {space_id, _} -> space_id end, fn {_, context_id} -> context_id end)

    Map.new(space_ids, fn space_id ->
      case Map.get(matches_by_space, space_id, []) do
        [context_id] -> {space_id, context_id}
        [] -> raise "No access context found for space #{space_id}"
        _ -> raise "Multiple access contexts found for space #{space_id}"
      end
    end)
  end

  defmodule Activity do
    use Operately.Schema

    schema "activities" do
      field :content, :map
      field :access_context_id, :binary_id

      timestamps(inserted_at: false)
    end
  end

  defmodule Context do
    use Operately.Schema

    schema "access_contexts" do
      field :group_id, :binary_id
    end
  end
end
