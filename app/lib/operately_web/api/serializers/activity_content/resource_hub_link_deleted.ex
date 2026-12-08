defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.ResourceHubLinkDeleted do
  alias OperatelyWeb.Api.Serializers.ResourceHubActivity

  def serialize(content, level: :essential) do
    ResourceHubActivity.parent_fields(content)
    |> Map.merge(%{
      link_name: content["link_name"],
      link: ResourceHubActivity.serialize_resource(content, "link"),
    })
  end
end
