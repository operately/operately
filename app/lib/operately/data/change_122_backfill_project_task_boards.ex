defmodule Operately.Data.Change122BackfillProjectTaskBoards do
  @moduledoc """
  Prepared for the coordinated project task-board cutover. Run only while legacy
  project task writes are paused; the schema preparation migration does not call it.
  """

  import Ecto.Query
  alias Operately.Repo

  @batch_size 250

  defmodule Project do
    use Operately.Schema

    # Deliberately omit deleted_at so soft-deleted projects are included.
    schema "projects" do
      field :task_statuses, {:array, :map}
      field :tasks_kanban_state, :map
      timestamps()
    end
  end

  defmodule Board do
    use Operately.Schema

    schema "task_boards" do
      field :project_id, :binary_id
      field :space_id, :binary_id
      field :name, :string
      field :task_statuses, {:array, :map}
      field :tasks_kanban_state, :map
      field :position, :integer
      field :archived_at, :naive_datetime
      timestamps()
    end
  end

  defmodule Task do
    use Operately.Schema

    schema "tasks" do
      field :project_id, :binary_id
      field :space_id, :binary_id
      field :board_id, :binary_id
    end
  end

  def run do
    {:ok, :ok} =
      Repo.transaction(fn ->
        from(p in Project, order_by: p.id, limit: ^@batch_size, lock: "FOR UPDATE")
        |> backfill_projects(nil)

        validate!()
      end)

    :ok
  end

  def validate! do
    invalid_projects =
      Repo.exists?(from p in Project, left_join: b in Board, on: b.project_id == p.id, where: is_nil(b.id) or not is_nil(b.archived_at))

    invalid_tasks =
      Repo.exists?(
        from t in Task,
          left_join: b in Board,
          on: b.id == t.board_id,
          where:
            (not is_nil(t.project_id) and (is_nil(b.project_id) or b.project_id != t.project_id or not is_nil(t.space_id))) or
              (not is_nil(b.project_id) and is_nil(t.project_id))
      )

    if invalid_projects or invalid_tasks, do: raise("Project task board cutover failed: missing board, archived board, or invalid task board ownership")
    :ok
  end

  defp backfill_projects(query, cursor) do
    page = if cursor, do: where(query, [p], p.id > ^cursor), else: query

    case Repo.all(page) do
      [] ->
        :ok

      projects ->
        project_ids = Enum.map(projects, & &1.id)
        insert_missing_boards(projects, project_ids)
        assign_tasks_to_boards(project_ids)

        if length(projects) == @batch_size, do: backfill_projects(query, List.last(projects).id)
    end
  end

  defp insert_missing_boards(projects, project_ids) do
    existing_project_ids =
      from(b in Board, where: b.project_id in ^project_ids, select: b.project_id)
      |> Repo.all()
      |> MapSet.new()

    boards = for project <- projects, not MapSet.member?(existing_project_ids, project.id), do: board_attrs(project)

    if boards != [], do: Repo.insert_all(Board, boards, [])
  end

  defp board_attrs(project) do
    # Copy raw payloads and explicit NULLs without applying current schema defaults.
    %{
      id: Ecto.UUID.generate(),
      project_id: project.id,
      name: "Tasks",
      task_statuses: project.task_statuses,
      tasks_kanban_state: project.tasks_kanban_state,
      position: 0,
      inserted_at: project.inserted_at,
      updated_at: project.updated_at
    }
  end

  defp assign_tasks_to_boards(project_ids) do
    from(t in Task,
      join: b in Board,
      on: b.project_id == t.project_id,
      where: t.project_id in ^project_ids and is_nil(t.board_id),
      update: [set: [board_id: b.id]]
    )
    |> Repo.update_all([])
  end
end
