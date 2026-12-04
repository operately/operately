defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.DiscussionPosting do
  alias OperatelyWeb.Api.Serializer

  def serialize(content, level: :essential) do
    %{
      space: Serializer.serialize(content["space"]),
      title: content["title"],
      discussion: Serializer.serialize(content["discussion"])
    }
  end
end
