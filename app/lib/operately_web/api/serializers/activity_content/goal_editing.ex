defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.GoalEditing do
  alias OperatelyWeb.Api.Serializer
  alias OperatelyWeb.Api.Serializers.Activity
  alias OperatelyWeb.Api.TypeNames

  def serialize(content, level: :essential) do
    %{
      goal: Activity.serialize_goal(content["goal"]),
      new_name: content["new_name"],
      old_name: content["old_name"],
      new_timeframe: Serializer.serialize(content["new_timeframe"], level: :essential),
      old_timeframe: Serializer.serialize(content["old_timeframe"], level: :essential),
      new_champion_id: content["new_champion_id"],
      old_champion_id: content["old_champion_id"],
      new_champion: Serializer.serialize(content["new_champion"], level: :essential),
      old_champion: Serializer.serialize(content["old_champion"], level: :essential),
      old_reviewer_id: content["old_reviewer_id"],
      new_reviewer_id: content["new_reviewer_id"],
      old_reviewer: Serializer.serialize(content["old_reviewer"], level: :essential),
      new_reviewer: Serializer.serialize(content["new_reviewer"], level: :essential),
      added_targets: serialize_added_targets(content),
      updated_targets: serialize_updated_targets(content),
      deleted_targets: serialize_deleted_targets(content)
    }
  end

  defp serialize_added_targets(content) do
    Enum.map(content["added_targets"], fn target ->
      TypeNames.tag_module(Operately.Goals.Target, %{id: target["id"], name: target["name"]})
    end)
  end

  defp serialize_updated_targets(content) do
    Enum.map(content["updated_targets"], fn target ->
      %{id: target["id"], old_name: target["old_name"], new_name: target["new_name"]}
    end)
  end

  defp serialize_deleted_targets(content) do
    Enum.map(content["deleted_targets"], fn target ->
      TypeNames.tag_module(Operately.Goals.Target, %{id: target["id"], name: target["name"]})
    end)
  end
end
