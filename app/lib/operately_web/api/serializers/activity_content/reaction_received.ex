defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.ReactionReceived do
  def serialize(content, level: :essential) do
    %{
      target_type: content.target_type,
      reactor_count: length(content.reactor_ids),
      path: content.path,
      location: content.location
    }
  end
end
