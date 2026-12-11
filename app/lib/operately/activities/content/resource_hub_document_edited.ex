defmodule Operately.Activities.Content.ResourceHubDocumentEdited do
  use Operately.Activities.Content

  embedded_schema do
    belongs_to :company, Operately.Companies.Company
    belongs_to :space, Operately.Groups.Group
    belongs_to :project, Operately.Projects.Project
    belongs_to :goal, Operately.Goals.Goal
    belongs_to :resource_hub, Operately.ResourceHubs.ResourceHub
    belongs_to :node, Operately.ResourceHubs.Node
    belongs_to :document, Operately.ResourceHubs.Document
    field :content, :map

    # Recipient IDs for this edit only
    field :edit_notification_recipient_ids, {:array, :string}
  end

  def changeset(attrs) do
    %__MODULE__{}
    |> cast(attrs, __schema__(:fields))
    |> validate_required(__schema__(:fields) -- [:project_id, :goal_id, :content, :edit_notification_recipient_ids])
  end

  def build(params) do
    changeset(params)
  end
end
