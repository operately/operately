defmodule OperatelyWeb.Mcp.Tools.Spaces.ListDiscussions do
  use OperatelyWeb.Mcp.Tool

  alias OperatelyWeb.Api.Spaces.ListDiscussions, as: SpaceDiscussionsList
  alias OperatelyWeb.Mcp.CollaborationInputs
  alias OperatelyWeb.Mcp.Helpers

  @impl true
  def definition do
    Definition.new!(
      name: "list_space_discussions",
      title: "List Space Discussions",
      description: "Lists discussions for one space. Set paginate to true for pages of 20, then pass next_cursor as cursor. Drafts are included on the first page only.",
      company_mode: :resource_derived,
      required_scopes: ["mcp:read"],
      safety_classification: :read_only,
      sort_order: 81,
      annotations: read_annotations(),
      security_schemes: read_security_schemes(),
      discovery_metadata: %{"category" => "spaces"},
      examples: [%{"title" => "List discussions for a space", "arguments" => %{"space_id" => "space_123", "paginate" => true}}],
      input_schema:
        JsonSchema.object(
          %{
            "space_id" => JsonSchema.string("The space identifier."),
            "paginate" => JsonSchema.boolean("Return up to 20 discussions per page.", default: false),
            "cursor" => JsonSchema.string("Opaque next_cursor from the preceding page.")
          },
          required: ["space_id"]
        ),
      output_schema:
        JsonSchema.object(
          %{
            "discussions" => JsonSchema.array(JsonSchema.any_object(), description: "Published discussions and your scheduled posts."),
            "next_cursor" => JsonSchema.nullable(JsonSchema.string("Cursor for the next page, or null on the last page.")),
            "my_drafts" => JsonSchema.array(JsonSchema.any_object(), description: "The caller's draft discussions.")
          },
          required: ["discussions", "my_drafts", "next_cursor"]
        )
    )
  end

  @impl true
  def call(conn, %{"space_id" => space_id} = arguments) do
    with {:ok, space_id} <- Helpers.decode_id(space_id),
         {:ok, inputs} <- Helpers.put_present(%{space_id: space_id}, arguments, "paginate", :paginate, &CollaborationInputs.boolean/1),
         {:ok, inputs} <- Helpers.put_present(inputs, arguments, "cursor", :cursor, &CollaborationInputs.string/1) do
      SpaceDiscussionsList.call(conn, inputs)
    end
  end
end
