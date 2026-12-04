defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.SpaceMemberRemoved do
  alias OperatelyWeb.Api.Serializer

  def serialize(content, level: :essential) do
    %{
      space: Serializer.serialize(content["space"]),
      member: %{id: content["member"].id, full_name: content["member"].full_name}
    }
  end
end
