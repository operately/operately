defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.CommentAdded do
  alias OperatelyWeb.Api.Serializer
  alias OperatelyWeb.Api.Serializers.Activity
  alias OperatelyWeb.Api.TypeNames
  alias OperatelyWeb.Paths

  def serialize(content, level: :essential) do
    %{
      comment: serialize_comment(content["comment"]),
      activity: content.activity && Activity.serialize(content.activity, comment_thread: :minimal)
    }
  end

  defp serialize_comment(nil), do: nil

  defp serialize_comment(comment) do
    if Ecto.assoc_loaded?(comment) do
      TypeNames.tag_module(Operately.Updates.Comment, %{
        id: Paths.comment_id(comment),
        content: Jason.encode!(comment.content),
        inserted_at: Serializer.serialize(comment.inserted_at)
      })
    else
      nil
    end
  end
end
