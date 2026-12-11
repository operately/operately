defmodule Operately.Activities.Content.DiscussionEditing do
  use Operately.Activities.Content

  embedded_schema do
    belongs_to :company, Operately.Companies.Company
    belongs_to :space, Operately.Groups.Group
    belongs_to :project, Operately.Projects.Project
    belongs_to :goal, Operately.Goals.Goal
    belongs_to :discussion, Operately.Messages.Message
    field :title, :string
    field :body, :map

    # Recipient IDs for this edit only
    field :edit_notification_recipient_ids, {:array, :string}
  end

  def changeset(attrs) do
    %__MODULE__{}
    |> cast(attrs, __schema__(:fields))
    |> validate_required([:company_id, :space_id, :discussion_id])
  end

  def build(params) do
    changeset(params)
  end
end
