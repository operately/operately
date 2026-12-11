defimpl OperatelyWeb.Api.Serializable, for: [Operately.Activities.Content.DiscussionEditing, Operately.Activities.Content.GoalDiscussionEditing] do
  alias Operately.Messages.Message
  alias OperatelyWeb.Api.Serializer
  alias OperatelyWeb.Paths

  def serialize(%Operately.Activities.Content.DiscussionEditing{discussion_id: nil}, level: :essential), do: %{}

  def serialize(content, level: :essential) do
    %{
      discussion_id: discussion_id(content.discussion),
      title: content.title,
      space: Serializer.serialize(content.space),
      project: Serializer.serialize(Map.get(content, :project)),
      goal: OperatelyWeb.Api.Serializers.Activity.goal_reference(Map.get(content, :goal))
    }
  end

  defp discussion_id(%Message{} = discussion), do: Paths.message_id(discussion)
  defp discussion_id(_), do: nil
end
