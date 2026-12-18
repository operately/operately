defmodule Operately.Data.Change139RepairProjectSearchGoalIds do
  @moduledoc "Repairs search entries left behind when a project's parent goal changed."

  import Ecto.Query
  alias Operately.Repo

  # Docs & Files entries also have a project_id but do not inherit the project's goal.
  @sources ~w(project milestone task discussion project_check_in project_retrospective)

  def run do
    from(entry in "search_entries",
      join: project in "projects",
      on: project.id == entry.project_id and project.company_id == entry.company_id,
      where: entry.source_type in ^@sources,
      where: fragment("? IS DISTINCT FROM ?", entry.goal_id, project.goal_id),
      update: [set: [goal_id: project.goal_id, updated_at: ^NaiveDateTime.utc_now(:second)]]
    )
    |> Repo.update_all([], timeout: :infinity)

    :ok
  end
end
