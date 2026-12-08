defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.ResourceHubFileCreated do
  alias OperatelyWeb.Api.Serializer
  alias OperatelyWeb.Api.Serializers.ResourceHubActivity

  def serialize(content, level: :essential) do
    ResourceHubActivity.parent_fields(content)
    |> Map.merge(%{
      files:
        case content["files"] do
          nil ->
            nil

          files ->
            files
            |> Enum.map(&ResourceHubActivity.attach_node(&1["file"], &1["node"]))
            |> Enum.reject(&is_nil/1)
            |> Serializer.serialize(level: :essential)
        end
    })
  end
end
