defmodule OperatelyWeb.Mcp.Tools.Goals.ListDiscussions do
  use OperatelyWeb.Mcp.Tool

  alias OperatelyWeb.Api.Goals.ListDiscussions, as: GoalDiscussionsList
  alias OperatelyWeb.Mcp.{CollaborationInputs, Helpers}

  @impl true
  def definition do
    Definition.new!(
      name: "list_goal_discussions",
      title: "List Goal Discussions",
      description: "Lists published discussions for one goal. Set include_my_drafts to include your drafts and scheduled discussions.",
      company_mode: :resource_derived,
      required_scopes: ["mcp:read"],
      safety_classification: :read_only,
      sort_order: 55,
      annotations: read_annotations(),
      security_schemes: read_security_schemes(),
      discovery_metadata: %{"category" => "goals"},
      examples: [
        %{"title" => "List published discussions", "arguments" => %{"goal_id" => "goal_123"}},
        %{"title" => "Include my drafts and scheduled discussions", "arguments" => %{"goal_id" => "goal_123", "include_my_drafts" => true}}
      ],
      input_schema:
        JsonSchema.object(
          %{
            "goal_id" => JsonSchema.string("The goal identifier."),
            "include_my_drafts" => JsonSchema.boolean("Also return the caller's drafts and scheduled discussions.", default: false)
          },
          required: ["goal_id"]
        ),
      output_schema:
        JsonSchema.object(
          %{
            "discussions" => JsonSchema.array(JsonSchema.any_object(), description: "The goal discussions.")
          },
          required: ["discussions"]
        )
    )
  end

  @impl true
  def call(conn, %{"goal_id" => goal_id} = arguments) do
    with {:ok, goal_id} <- Helpers.decode_id(goal_id),
         {:ok, include_my_drafts} <- CollaborationInputs.boolean(Map.get(arguments, "include_my_drafts", false)) do
      GoalDiscussionsList.call(conn, %{goal_id: goal_id, include_my_drafts: include_my_drafts})
    end
  end
end
