defmodule OperatelyWeb.Mcp.Tools.Goals.GetDiscussion do
  use OperatelyWeb.Mcp.Tool

  alias OperatelyWeb.Api.Goals.GetDiscussion, as: GoalDiscussionGet
  alias OperatelyWeb.Mcp.Helpers

  @impl true
  def definition do
    Definition.new!(
      name: "get_goal_discussion",
      title: "Get Goal Discussion",
      description: "Returns a published goal discussion or the caller's draft or scheduled discussion by ID, with replies.",
      company_mode: :resource_derived,
      required_scopes: ["mcp:read"],
      safety_classification: :read_only,
      sort_order: 56,
      annotations: read_annotations(),
      security_schemes: read_security_schemes(),
      discovery_metadata: %{"category" => "goals"},
      examples: [%{"title" => "Open a goal discussion or reopen a draft", "arguments" => %{"discussion_id" => "message_123"}}],
      input_schema:
        JsonSchema.object(
          %{
            "discussion_id" => JsonSchema.string("The goal discussion identifier.")
          },
          required: ["discussion_id"]
        ),
      output_schema:
        JsonSchema.object(
          %{
            "discussion" => JsonSchema.any_object("The matching goal discussion.")
          },
          required: ["discussion"]
        )
    )
  end

  @impl true
  def call(conn, %{"discussion_id" => discussion_id}) do
    with {:ok, discussion_id} <- Helpers.decode_id(discussion_id),
         {:ok, %{discussion: discussion}} <- GoalDiscussionGet.call(conn, %{id: discussion_id}) do
      {:ok, %{discussion: Map.put(discussion, :comments, Helpers.load_comments(conn, discussion_id, :message))}}
    end
  end
end
