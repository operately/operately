defmodule OperatelyWeb.Mcp.Tools.Goals.DiscardDiscussion do
  use OperatelyWeb.Mcp.Tool

  alias OperatelyWeb.Api.Goals.DiscardDiscussion, as: GoalDiscardDiscussion
  alias OperatelyWeb.Mcp.Helpers

  @impl true
  def definition do
    Definition.new!(
      name: "discard_goal_discussion",
      title: "Discard Goal Discussion",
      description: "Discards a draft or scheduled goal discussion.",
      company_mode: :resource_derived,
      required_scopes: ["mcp:write"],
      safety_classification: :destructive,
      sort_order: 214,
      annotations: destructive_annotations(),
      security_schemes: destructive_security_schemes(),
      discovery_metadata: %{"category" => "goals"},
      examples: [%{"title" => "Discard a discussion draft", "arguments" => %{"discussion_id" => "discussion_123"}}],
      input_schema:
        JsonSchema.object(
          %{"discussion_id" => JsonSchema.string("The unpublished goal discussion identifier.")},
          required: ["discussion_id"]
        ),
      output_schema:
        JsonSchema.object(
          %{"success" => JsonSchema.boolean("True when the discussion is discarded.")},
          required: ["success"]
        )
    )
  end

  @impl true
  def call(conn, %{"discussion_id" => discussion_id}) do
    with {:ok, discussion_id} <- Helpers.decode_id(discussion_id),
         {:ok, _result} <- GoalDiscardDiscussion.call(conn, %{id: discussion_id}) do
      {:ok, %{success: true}}
    end
  end
end
