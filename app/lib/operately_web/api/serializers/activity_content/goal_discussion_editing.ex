defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.GoalDiscussionEditing do
  alias Operately.Messages.Message
  alias OperatelyWeb.Paths

  def serialize(%{discussion: %Message{} = discussion}, level: :essential) do
    %{discussion_id: Paths.message_id(discussion)}
  end

  def serialize(_content, level: :essential), do: %{discussion_id: nil}
end
