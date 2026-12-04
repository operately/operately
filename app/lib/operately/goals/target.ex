defmodule Operately.Goals.Target do
  use Operately.Schema
  use Gettext, backend: OperatelyWeb.Gettext

  schema "targets" do
    belongs_to(:goal, Operately.Goals.Goal)
    belongs_to(:kpi, Operately.Kpis.Kpi)

    # A dated baseline survives deletion of its source KPI. Manual targets have no baseline period.
    field(:baseline_period, :date)
    field(:closing_value, :float)
    field(:closing_period, :date)
    field(:from, :float)
    field(:name, :string)
    field(:to, :float)
    field(:unit, :string)
    field(:index, :integer)

    field(:value, :float)
    field(:reading_period, :date, virtual: true)
    field(:kpi_name, :string, virtual: true)
    field(:kpi_space_id, :binary_id, virtual: true)

    timestamps()
  end

  def changeset(attrs = %{}) do
    changeset(%__MODULE__{}, attrs)
  end

  def changeset(target, attrs) do
    target
    |> cast(attrs, [:name, :from, :to, :unit, :goal_id, :index, :value, :kpi_id, :baseline_period])
    |> validate_required([:name, :from, :to, :unit, :goal_id, :index, :value])
    |> validate_kpi_source()
    |> clear_previous_source_reading()
    |> validate_length(:name, max: 255, count: :codepoints)
    |> validate_length(:unit, max: 255, count: :codepoints)
    |> foreign_key_constraint(:kpi_id)
    |> check_constraint(:baseline_period, name: :targets_kpi_baseline_required)
  end

  defp clear_previous_source_reading(changeset) do
    if changeset.data.id && changed?(changeset, :kpi_id) do
      # A concurrent close may have saved a reading since this target was loaded.
      changeset |> force_change(:closing_value, nil) |> force_change(:closing_period, nil)
    else
      changeset
    end
  end

  defp validate_kpi_source(changeset) do
    if changed?(changeset, :kpi_id) or changed?(changeset, :baseline_period) do
      validate_required(changeset, [:kpi_id, :baseline_period])
    else
      changeset
    end
  end

  @doc """
  Formats a target value according to its type and unit.
  Handles both integer and float values, ensuring consistent display.
  """
  def format_value(%__MODULE__{value: nil}), do: gettext("Unavailable")

  def format_value(%__MODULE__{value: value, unit: unit}) when is_number(value) do
    formatted_value =
      cond do
        is_integer(value) -> value
        value == trunc(value) -> trunc(value)
        true -> Float.round(value, 2)
      end

    if unit == "%", do: "#{formatted_value}%", else: "#{formatted_value} #{unit}"
  end

  def pending?(%__MODULE__{value: nil}), do: true

  def pending?(target = %__MODULE__{}) do
    cond do
      target.from < target.to -> target.value < target.to
      target.from > target.to -> target.value > target.to
      true -> false
    end
  end

  def target_progress_percentage(%__MODULE__{value: nil}), do: 0

  def target_progress_percentage(target = %__MODULE__{}) do
    from = target.from
    to = target.to
    current = target.value

    cond do
      from == to ->
        0

      from < to ->
        cond do
          current > to -> 100
          current < from -> 0
          true -> (current - from) / (to - from) * 100
        end

      from > to ->
        cond do
          current < to -> 100
          current > from -> 0
          true -> (from - current) / (from - to) * 100
        end
    end
  end
end
