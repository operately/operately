defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.SpaceMembersAdded do
  alias OperatelyWeb.Api.Serializers.Activity

  def serialize(content, level: :essential) do
    %{
      space: Activity.serialize_space(content["space"]),
      members: Enum.map(content["members"], fn m -> %{id: m.person_id, full_name: m.person_name} end)
    }
  end
end
