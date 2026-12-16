defmodule Operately.Tasks.Task do
  use Operately.Schema
  use Operately.Repo.Getter

  alias Operately.Repo.Getter.Profile

  @behaviour Operately.WorkMaps.WorkMapItem

  @type t :: %__MODULE__{
          id: Ecto.UUID.t() | nil,
          name: String.t() | nil,
          priority: String.t() | nil,
          size: String.t() | nil,
          description: map() | nil,
          due_date: %Operately.ContextualDates.ContextualDate{} | nil,
          reminders: [Operately.Tasks.Reminder.t()],
          status: String.t(),
          task_status: Operately.Tasks.Status.t() | nil,
          archived_at: NaiveDateTime.t() | nil,
          closed_at: NaiveDateTime.t() | nil,
          reopened_at: NaiveDateTime.t() | nil,
          creator_id: Ecto.UUID.t() | nil,
          milestone_id: Ecto.UUID.t() | nil,
          project_id: Ecto.UUID.t() | nil,
          space_id: Ecto.UUID.t() | nil,
          board_id: Ecto.UUID.t() | nil,
          permissions: map() | nil,
          comments_count: integer() | nil,
          available_statuses: list() | nil,
          inserted_at: NaiveDateTime.t() | nil,
          updated_at: NaiveDateTime.t() | nil
        }

  schema "tasks" do
    belongs_to :creator, Operately.People.Person
    belongs_to :milestone, Operately.Projects.Milestone
    belongs_to :project, Operately.Projects.Project
    belongs_to :space, Operately.Groups.Group
    belongs_to :board, Operately.Tasks.TaskBoard
    belongs_to :subscription_list, Operately.Notifications.SubscriptionList, foreign_key: :subscription_list_id

    has_one :project_space, through: [:project, :group]
    has_one :project_access_context, through: [:project, :access_context]
    has_one :space_access_context, through: [:space, :access_context]
    has_one :company, through: [:creator, :company]

    has_many :assignees, Operately.Tasks.Assignee
    has_many :assigned_people, through: [:assignees, :person]

    has_many :comments, Operately.Updates.Comment, where: [entity_type: {:in, [:project_task, :space_task]}], foreign_key: :entity_id

    field :name, :string
    field :priority, :string
    field :size, :string
    field :description, :map

    # Company transfers still include this legacy database column.
    field :deprecated_due_date, :naive_datetime

    embeds_one :due_date, Operately.ContextualDates.ContextualDate, on_replace: :update
    embeds_many :reminders, Operately.Tasks.Reminder, on_replace: :delete

    embeds_one :task_status, Operately.Tasks.Status, on_replace: :update
    field :archived_at, :naive_datetime
    field :closed_at, :naive_datetime
    field :reopened_at, :naive_datetime

    # Deprecated: use task_status embed instead
    field :status, :string, default: "todo"

    # populated with after load hooks
    field :permissions, :any, virtual: true
    field :comments_count, :integer, virtual: true
    field :available_statuses, {:array, :map}, virtual: true
    field :assigned_at, :naive_datetime, virtual: true

    timestamps(type: :naive_datetime_usec)
    requester_access_level()
    request_info()
  end

  def changeset(attrs) do
    changeset(%__MODULE__{}, attrs)
  end

  def changeset(task, attrs) do
    task
    |> cast(attrs, [
      :name,
      :description,
      :size,
      :priority,
      :creator_id,
      :status,
      :archived_at,
      :closed_at,
      :reopened_at,
      :milestone_id,
      :project_id,
      :space_id,
      :board_id,
      :subscription_list_id
    ])
    |> cast_embed(:due_date)
    |> cast_embed(:reminders)
    |> cast_embed(:task_status)
    |> put_default_task_status()
    |> validate_required([:name, :description, :creator_id, :subscription_list_id])
    |> validate_project_or_group()
    |> prepare_changes(&assign_and_validate_board/1)
    |> Operately.Blobs.Attachments.validate_tracking()
  end

  def status_change_attrs(task, new_status) do
    %{
      task_status: task_status_attrs(new_status),
      status: new_status.value,
      closed_at: next_closed_at(task, new_status),
      reopened_at: next_reopened_at(task, new_status)
    }
  end

  def getter_profile(:default) do
    %Profile{access_contexts: [:project_access_context, :space_access_context]}
  end

  def creation_order, do: [asc: :inserted_at, asc: :id]

  def sort_by_creation(tasks) do
    Enum.sort(tasks, fn a, b ->
      case NaiveDateTime.compare(created_at(a), created_at(b)) do
        :lt -> true
        :gt -> false
        :eq -> a.id <= b.id
      end
    end)
  end

  defp created_at(task), do: task.inserted_at || ~N[0001-01-01 00:00:00]

  @impl Operately.WorkMaps.WorkMapItem
  def status(task = %__MODULE__{}) do
    task.task_status
  end

  @impl Operately.WorkMaps.WorkMapItem
  def state(task = %__MODULE__{}) do
    cond do
      task.closed_at -> :closed
      task.task_status && task.task_status.closed -> :closed
      true -> :active
    end
  end

  @impl Operately.WorkMaps.WorkMapItem
  def next_step(_task = %__MODULE__{}) do
    ""
  end

  @impl Operately.WorkMaps.WorkMapItem
  def progress_percentage(_task = %__MODULE__{}) do
    0.0
  end

  defp put_default_task_status(changeset) do
    case Ecto.Changeset.get_field(changeset, :task_status) do
      nil -> Ecto.Changeset.put_embed(changeset, :task_status, Operately.Tasks.Status.default_task_status())
      _ -> changeset
    end
  end

  defp next_closed_at(task, new_status) do
    cond do
      new_status.closed && task.closed_at -> task.closed_at
      new_status.closed -> NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
      true -> nil
    end
  end

  defp next_reopened_at(task, new_status) do
    was_closed = not is_nil(task.closed_at) or (task.task_status && task.task_status.closed)

    if was_closed && !new_status.closed do
      NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
    else
      task.reopened_at
    end
  end

  defp task_status_attrs(status) when is_struct(status), do: Map.from_struct(status)
  defp task_status_attrs(status), do: status

  defp validate_project_or_group(changeset) do
    project_id = Ecto.Changeset.get_field(changeset, :project_id)
    space_id = Ecto.Changeset.get_field(changeset, :space_id)

    case {project_id, space_id} do
      {nil, nil} ->
        changeset
        |> Ecto.Changeset.add_error(:project_id, "either project_id or space_id must be present")
        |> Ecto.Changeset.add_error(:space_id, "either project_id or space_id must be present")

      {nil, _} ->
        changeset

      {_, nil} ->
        changeset

      {_, _} ->
        changeset
        |> Ecto.Changeset.add_error(:project_id, "cannot have both project_id and space_id")
        |> Ecto.Changeset.add_error(:space_id, "cannot have both project_id and space_id")
    end
  end

  def task_type(task = %__MODULE__{}) do
    cond do
      is_nil(task.project_id) -> "space"
      is_nil(task.space_id) -> "project"
    end
  end

  #
  # Scopes
  #

  import Ecto.Query, only: [from: 2]

  def scope_company(query, company_id) do
    from t in query, join: c in assoc(t, :company), where: c.id == ^company_id
  end

  def scope_space(query, space_id) do
    from t in query, where: t.space_id == ^space_id
  end

  def scope_milestone(query, milestone_id) do
    from t in query, where: t.milestone_id == ^milestone_id
  end

  #
  # After load hooks
  #

  def load_comments_count(tasks) do
    task_ids = Enum.map(tasks, & &1.id)

    counts =
      from(c in Operately.Updates.Comment,
        where: c.entity_id in ^task_ids and c.entity_type in [:project_task, :space_task],
        group_by: c.entity_id,
        select: {c.entity_id, count(c.id)}
      )
      |> Operately.Repo.all()
      |> Enum.into(%{})

    Enum.map(tasks, fn t ->
      count = Map.get(counts, t.id, 0)
      Map.put(t, :comments_count, count)
    end)
  end

  def set_permissions(task = %__MODULE__{}, company_read_only \\ false) do
    perms = Operately.Projects.Permissions.calculate(task.request_info.access_level, company_read_only: company_read_only)
    Map.put(task, :permissions, perms)
  end

  def available_statuses(task = %__MODULE__{}) do
    task = Operately.Repo.preload(task, :board)
    if task.board && Operately.Tasks.TaskBoard.owns_task?(task.board, task), do: task.board.task_statuses || [], else: []
  end

  defp assign_and_validate_board(changeset) do
    space_id = get_field(changeset, :space_id)
    project_id = get_field(changeset, :project_id)
    board_id = get_field(changeset, :board_id)

    board_id = board_id || default_board_id(changeset.repo, project_id, space_id)
    board = board_id && changeset.repo.get(Operately.Tasks.TaskBoard, board_id)

    changeset =
      if board && {board.project_id, board.space_id} == {project_id, space_id},
        do: put_change(changeset, :board_id, board.id),
        else: add_error(changeset, :board_id, "is invalid")

    case get_field(changeset, :milestone_id) do
      nil -> changeset
      id ->
        milestone = changeset.repo.get(Operately.Projects.Milestone, id)
        if milestone && milestone.project_id == project_id, do: changeset, else: add_error(changeset, :milestone_id, "is invalid")
    end
  end

  defp default_board_id(repo, project_id, nil) when not is_nil(project_id),
    do: repo.one(from b in Operately.Tasks.TaskBoard, where: b.project_id == ^project_id, select: b.id)

  defp default_board_id(repo, nil, space_id) when not is_nil(space_id),
    do: repo.one(from s in Operately.Groups.Group, where: s.id == ^space_id, select: s.default_task_board_id)

  defp default_board_id(_repo, _project_id, _space_id), do: nil

  def preload_available_statuses(task = %__MODULE__{}) do
    Map.put(task, :available_statuses, available_statuses(task))
  end
end
