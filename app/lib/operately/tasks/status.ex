defmodule Operately.Tasks.Status do
  def __api_typename__, do: "task_status"

  use Ecto.Schema
  import Ecto.Changeset
  import Ecto.Query, only: [from: 2]

  @primary_key {:id, :string, autogenerate: false}

  # The original color encodes the workflow type. Only display_color is cosmetic.
  @valid_colors [:gray, :blue, :green, :red]
  @display_colors @valid_colors ++ [:orange, :yellow, :purple, :pink, :teal]

  @type t :: %__MODULE__{
          id: String.t() | nil,
          label: String.t() | nil,
          color: :gray | :blue | :green | :red,
          display_color: :gray | :blue | :green | :red | :orange | :yellow | :purple | :pink | :teal | nil,
          index: integer() | nil,
          value: String.t() | nil,
          closed: boolean() | nil
        }

  embedded_schema do
    field :label, :string
    field :color, Ecto.Enum, values: @valid_colors
    field :display_color, Ecto.Enum, values: @display_colors
    field :index, :integer
    field :value, :string
    field :closed, :boolean, default: false
  end

  def changeset(task_status, attrs) do
    task_status
    |> cast(attrs, [:id | __schema__(:fields)])
    |> validate_required([:id, :label, :color, :index])
  end

  def replacement_required?(parent, next_statuses, replacements) do
    retained_ids = Enum.map(next_statuses, & &1.id)
    replaced_ids = Enum.map(replacements, & &1.deleted_status_id)
    removed_ids = Enum.map(parent.task_statuses, & &1.id) -- (retained_ids ++ replaced_ids)

    removed_ids != [] and
      Operately.Repo.exists?(from t in Ecto.assoc(parent, :tasks), where: fragment("?->>'id'", t.task_status) in ^removed_ids)
  end

  @doc """
  Returns the default task statuses for a project.
  """
  def default_task_statuses do
    [
      %__MODULE__{
        id: Ecto.UUID.generate(),
        label: "Not started",
        color: :gray,
        value: "pending",
        index: 0,
        closed: false
      },
      %__MODULE__{
        id: Ecto.UUID.generate(),
        label: "In progress",
        color: :blue,
        value: "in_progress",
        index: 1,
        closed: false
      },
      %__MODULE__{
        id: Ecto.UUID.generate(),
        label: "Done",
        color: :green,
        value: "done",
        index: 2,
        closed: true
      },
      %__MODULE__{
        id: Ecto.UUID.generate(),
        label: "Canceled",
        color: :red,
        value: "canceled",
        index: 3,
        closed: true
      }
    ]
  end

  @doc """
  Returns the default task status for a task.
  """
  def default_task_status do
    %__MODULE__{
      id: Ecto.UUID.generate(),
      label: "Not started",
      color: :gray,
      value: "pending",
      index: 0,
      closed: false
    }
  end

  def valid_colors, do: @valid_colors
  def display_colors, do: @display_colors
end
