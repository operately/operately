defmodule OperatelyWeb.Mcp.Tools.Goals.CreateCheckIn do
  use OperatelyWeb.Mcp.Tool

  alias OperatelyWeb.Api.Goals.CreateCheckIn, as: GoalCreateCheckIn
  alias Operately.RichContent.FromMarkdown
  alias OperatelyWeb.Mcp.Tools.Goals.CheckInInputs
  alias OperatelyWeb.Mcp.Helpers

  @valid_statuses ["on_track", "caution", "off_track"]

  @impl true
  def definition do
    Definition.new!(
      name: "create_goal_check_in",
      title: "Create Goal Check-In",
      description: "Creates a new goal check-in for one goal.",
      company_mode: :resource_derived,
      required_scopes: ["mcp:write"],
      safety_classification: :write,
      sort_order: 112,
      annotations: write_annotations(),
      security_schemes: write_security_schemes(),
      discovery_metadata: %{"category" => "goals"},
      examples: [
        %{
          "title" => "Create a goal check-in",
          "arguments" => %{
            "goal_id" => "growth-goal--abc123",
            "status" => "caution",
            "content" => "We are blocked on external dependencies."
          }
        },
        %{
          "title" => "Create a check-in with automatic notifications turned off",
          "arguments" => %{
            "goal_id" => "growth-goal--abc123",
            "status" => "on_track",
            "content" => "Progress is on track.",
            "notify_everyone" => false
          }
        }
      ],
      input_schema:
        JsonSchema.object(
          %{
            "goal_id" => JsonSchema.string("The goal identifier."),
            "status" => JsonSchema.string("The goal status for this check-in.", enum: @valid_statuses),
            "post_as_draft" => JsonSchema.boolean("Save as a draft instead of publishing. Defaults to false."),
            "scheduled_at" => JsonSchema.string("Schedule publication at an ISO 8601 instant with an explicit timezone offset.", format: "date-time"),
            "content" => JsonSchema.string("Plain text or simple markdown content for the check-in."),
            "notify_person_ids" =>
              JsonSchema.array(
                JsonSchema.string("A person identifier."),
                description: "Person IDs to notify on publication. An empty list opts out of automatic notifications unless notify_everyone is true."
              ),
            "notify_everyone" => JsonSchema.boolean("Enable the existing broadcast on publication. Defaults to true only when both notification options are omitted.")
          }
          |> Map.merge(CheckInInputs.schema_properties()),
          required: ["goal_id", "status", "content"]
        ),
      output_schema:
        JsonSchema.object(
          %{
            "check_in" => JsonSchema.any_object("The created goal check-in.")
          },
          required: ["check_in"]
        )
    )
  end

  @impl true
  def call(conn, %{"goal_id" => goal_id, "status" => status, "content" => content} = arguments) do
    with {:ok, goal_id} <- Helpers.decode_id(goal_id),
         {:ok, rich_content} <- FromMarkdown.to_rich_text(content),
         {:ok, progress_inputs} <- CheckInInputs.decode(arguments),
         {:ok, publishing_inputs} <- Helpers.decode_creation_publishing_inputs(arguments),
         {:ok, notification_inputs} <- Helpers.decode_posting_notification_inputs(arguments),
         {:ok, %{update: check_in}} <-
           GoalCreateCheckIn.call(
             conn,
             Map.merge(
               %{
                 goal_id: goal_id,
                 status: status,
                 content: rich_content
               },
               notification_inputs |> Map.merge(publishing_inputs) |> Map.merge(progress_inputs)
             )
           ) do
      {:ok, %{check_in: check_in}}
    end
  end
end
