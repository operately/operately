defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.SpaceMembersAdded do
  alias OperatelyWeb.Api.Serializer

  def serialize(content, level: :essential) do
    %{
      space: Serializer.serialize(content["space"]),
      members: Enum.map(content["members"], fn m -> %{id: m.person_id, full_name: m.person_name} end)
    }
  end
end
