defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.CommentAdded do
  alias OperatelyWeb.Api.Serializer
  alias OperatelyWeb.Api.Serializers.Activity

  def serialize(content, level: :essential) do
    %{
      comment: Serializer.serialize(content["comment"]),
      activity: content.activity && Activity.serialize(content.activity, comment_thread: :minimal)
    }
  end
end
