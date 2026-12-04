defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.DiscussionPosting do
  alias OperatelyWeb.Api.Serializers.Activity

  def serialize(content, level: :essential) do
    %{
      space: Activity.serialize_space(content["space"]),
      discussion: Activity.serialize_discussion(content["discussion"])
    }
  end
end
