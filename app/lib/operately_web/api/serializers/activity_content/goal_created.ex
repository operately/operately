defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.GoalCreated do
  alias OperatelyWeb.Api.Serializer

  def serialize(content, level: :essential) do
    %{
      goal: Serializer.serialize(content["goal"])
    }
  end
end
