defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.DiscussionEditing do
  alias Operately.Messages.Message
  alias OperatelyWeb.Api.Serializer
  alias OperatelyWeb.Paths

  def serialize(%{discussion_id: nil, goal_id: nil}, level: :essential), do: %{}

  def serialize(content, level: :essential) do
    %{
      discussion_id: discussion_id(content.discussion),
      title: content.title,
      space: Serializer.serialize(content.space),
      project: Serializer.serialize(content.project),
      goal: OperatelyWeb.Api.Serializers.Activity.goal_reference(content.goal)
    }
  end

  defp discussion_id(%Message{} = discussion), do: Paths.message_id(discussion)
  defp discussion_id(_), do: nil
end
