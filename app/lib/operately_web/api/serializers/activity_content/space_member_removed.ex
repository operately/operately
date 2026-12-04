defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.SpaceMemberRemoved do
  alias OperatelyWeb.Api.Serializers.Activity

  def serialize(content, level: :essential) do
    %{
      space: Activity.serialize_space(content["space"]),
      member: %{id: content["member"].id, full_name: content["member"].full_name}
    }
  end
end
