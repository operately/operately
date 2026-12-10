defmodule Operately.Activities.Content.ReactionReceived do
  use Operately.Activities.Content

  embedded_schema do
    belongs_to :company, Operately.Companies.Company

    field :target_id, Ecto.UUID
    field :target_type, Ecto.Enum, values: Operately.Notifications.ReactionTarget.types()
    field :reactor_ids, {:array, Ecto.UUID}
    field :path, :string, virtual: true
    field :location, :string, virtual: true
  end

  def build(attrs), do: changeset(attrs)

  def changeset(attrs) do
    %__MODULE__{}
    |> cast(attrs, [:company_id, :target_id, :target_type, :reactor_ids])
    |> validate_required([:company_id, :target_id, :target_type, :reactor_ids])
  end
end
