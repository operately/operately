defmodule OperatelyWeb.Api.Serializers.ResourceHubActivity do
  alias Operately.ResourceHubs.{Document, File, Folder, Link, Node}
  alias OperatelyWeb.Api.Serializer

  def parent_fields(content) do
    %{
      goal: Serializer.serialize(content["goal"], level: :essential),
      project: Serializer.serialize(content["project"], level: :essential),
      space: Serializer.serialize(content["space"], level: :essential),
      resource_hub: Serializer.serialize(content["resource_hub"], level: :essential),
    }
  end

  def serialize_resource(content, key, node_key \\ "node") do
    content
    |> then(& &1[key])
    |> attach_node(content[node_key])
    |> Serializer.serialize(level: :essential)
  end

  @node_resources [Document, File, Folder, Link]
  def attach_node(%schema{} = resource, %Node{} = node) when schema in @node_resources, do: %{resource | node: node}
  def attach_node(%schema{node: %Node{}} = resource, _node) when schema in @node_resources, do: resource
  def attach_node(_resource, _node), do: nil
end
