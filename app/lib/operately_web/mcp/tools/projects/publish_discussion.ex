defmodule OperatelyWeb.Mcp.Tools.Projects.PublishDiscussion do
  use OperatelyWeb.Mcp.Tool

  alias OperatelyWeb.Api.Projects.Discussions.Publish, as: ProjectPublishDiscussion
  alias OperatelyWeb.Mcp.Helpers

  @impl true
  def definition do
    Definition.new!(
      name: "publish_project_discussion",
      title: "Publish Project Discussion",
      description: "Publishes a draft or scheduled project discussion immediately.",
      company_mode: :resource_derived,
      required_scopes: ["mcp:write"],
      safety_classification: :write,
      sort_order: 134,
      annotations: write_annotations(),
      security_schemes: write_security_schemes(),
      discovery_metadata: %{"category" => "projects"},
      examples: [%{"title" => "Publish a draft discussion", "arguments" => %{"discussion_id" => "discussion_123"}}],
      input_schema:
        JsonSchema.object(
          %{"discussion_id" => JsonSchema.string("The unpublished project discussion identifier.")},
          required: ["discussion_id"]
        ),
      output_schema:
        JsonSchema.object(
          %{"discussion" => JsonSchema.any_object("The published discussion.")},
          required: ["discussion"]
        )
    )
  end

  @impl true
  def call(conn, %{"discussion_id" => discussion_id}) do
    with {:ok, discussion_id} <- Helpers.decode_id(discussion_id) do
      ProjectPublishDiscussion.call(conn, %{id: discussion_id})
    end
  end
end
