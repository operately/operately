defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.GoalTimeframeEditing do
  alias OperatelyWeb.Api.Serializer

  def serialize(content, level: :essential) do
    %{
      goal: Serializer.serialize(content["goal"]),
      new_timeframe: Serializer.serialize(content["new_timeframe"], level: :essential),
      old_timeframe: Serializer.serialize(content["old_timeframe"], level: :essential)
    }
  end
end
