defmodule Operately.Data.Change031AddRetrospectiveToProjectClosedActivity do
  import Ecto.Query, only: [from: 2]

  alias Ecto.Changeset
  alias Operately.Repo
  alias __MODULE__.{Activity, Project, Retrospective}

  def run do
    Repo.transaction(fn ->
      from(a in Activity, where: a.action == "project_closed")
      |> Repo.all()
      |> update_activities()
    end)
  end

  defp update_activities([]), do: :ok

  defp update_activities(activities) do
    project_ids = activities |> Enum.map(& &1.content["project_id"]) |> Enum.uniq()
    project_details = fetch_project_details(project_ids)

    Enum.each(activities, &update_activity(&1, project_details))
  end

  defp fetch_project_details(project_ids) do
    from(p in Project,
      join: r in Retrospective,
      on: r.project_id == p.id,
      where: p.id in ^project_ids,
      select: {p.id, p.group_id, r.id}
    )
    |> Repo.all()
    |> Enum.reduce(%{}, fn {project_id, space_id, retrospective_id}, details ->
      Map.update(details, project_id, {space_id, retrospective_id}, fn _ ->
        raise "Multiple retrospectives found for project #{project_id}"
      end)
    end)
  end

  defp update_activity(activity, project_details) do
    case Map.fetch(project_details, activity.content["project_id"]) do
      {:ok, {space_id, retrospective_id}} ->
        content = Map.merge(activity.content, %{"space_id" => space_id, "retrospective_id" => retrospective_id})

        activity
        |> Changeset.change(content: content)
        |> Repo.update!()

      :error ->
        :ok
    end
  end

  defmodule Activity do
    use Operately.Schema

    schema "activities" do
      field :action, :string
      field :content, :map

      timestamps(inserted_at: false)
    end
  end

  defmodule Project do
    use Operately.Schema

    schema "projects" do
      field :group_id, :binary_id

      timestamps()
    end
  end

  defmodule Retrospective do
    use Operately.Schema

    schema "project_retrospectives" do
      field :project_id, :binary_id

      timestamps()
    end
  end
end
