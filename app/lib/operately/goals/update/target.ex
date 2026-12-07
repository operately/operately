defmodule Operately.Goals.Update.Target do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key false

  embedded_schema do
    field :id, :string
    field :name, :string
    field :value, :float
    field :unit, :string
    field :kpi_id, Ecto.UUID
    field :baseline_period, :date
    field :previous_value, :float
    field :index, :integer
    field :from, :float
    field :to, :float
  end

  def changeset(target, attrs) do
    changeset = cast(target, attrs, __schema__(:fields))
    required = [:id, :name, :unit, :index, :from, :to]

    if get_field(changeset, :baseline_period) do
      validate_required(changeset, [:kpi_id | required])
    else
      validate_required(changeset, [:value, :previous_value | required])
    end
  end

  def format_value(target) do
    Operately.Goals.Target.format_value(%Operately.Goals.Target{value: target.value, unit: target.unit})
  end
end
