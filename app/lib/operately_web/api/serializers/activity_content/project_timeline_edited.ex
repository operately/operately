defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.ProjectTimelineEdited do
  alias OperatelyWeb.Api.Serializer

  def serialize(content, level: :essential) do
    %{
      project: Serializer.serialize(content.project),
      old_start_date: Serializer.serialize(content.old_start_date),
      new_start_date: Serializer.serialize(content.new_start_date),
      old_end_date: Serializer.serialize(content.old_end_date),
      new_end_date: Serializer.serialize(content.new_end_date),
      new_milestones: Serializer.serialize(content.new_milestones),
      updated_milestones: Serializer.serialize(content.milestone_updates)
    }
  end
end
