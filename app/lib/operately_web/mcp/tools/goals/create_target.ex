defmodule OperatelyWeb.Mcp.Tools.Goals.CreateTarget do
  use OperatelyWeb.Mcp.Tool

  alias OperatelyWeb.Api.Goals.CreateTarget, as: GoalCreateTarget
  alias OperatelyWeb.Mcp.Helpers
  alias OperatelyWeb.Paths

  @impl true
  def definition do
    Definition.new!(
      name: "create_goal_target",
      title: "Create Goal Target",
      description: "Adds a manual or KPI-backed numeric target. For a manual target, supply start_value, target_value, and unit. For a KPI, select a baseline entry and supply target_value or percentage_change.",
      company_mode: :resource_derived,
      required_scopes: ["mcp:write"],
      safety_classification: :write,
      sort_order: 154,
      annotations: write_annotations(),
      security_schemes: write_security_schemes(),
      discovery_metadata: %{"category" => "goals"},
      examples: [
        %{
          "title" => "Add a revenue target",
          "arguments" => %{
            "goal_id" => "goal_123",
            "name" => "Monthly revenue",
            "start_value" => 10,
            "target_value" => 50,
            "unit" => "USD"
          }
        },
        %{
          "title" => "Grow weekly active teams by 20%",
          "arguments" => %{"goal_id" => "goal_123", "name" => "Weekly active teams", "kpi_id" => "kpi_123", "baseline_entry_id" => "entry_123", "percentage_change" => 20}
        }
      ],
      input_schema:
        JsonSchema.object(
          %{
            "goal_id" => JsonSchema.string("The goal identifier."),
            "kpi_id" => JsonSchema.string("The source KPI identifier."),
            "baseline_entry_id" => JsonSchema.string("The identifier of the selected reading on the source KPI."),
            "percentage_change" => JsonSchema.number("Signed percentage change from the measured baseline. Use an absolute target_value for a zero baseline."),
            "name" => JsonSchema.string("The target name. Maximum 255 characters.") |> Map.put("maxLength", 255),
            "start_value" => JsonSchema.number("The starting value of the target."),
            "target_value" => JsonSchema.number("The value the target is aiming for."),
            "unit" => JsonSchema.string("The unit for the target values, for example USD or percent. Maximum 255 characters.") |> Map.put("maxLength", 255)
          },
          required: ["goal_id", "name"]
        ),
      output_schema:
        JsonSchema.object(
          %{
            "success" => JsonSchema.boolean("True when the target is created."),
            "target_id" => JsonSchema.string("The created target identifier.")
          },
          required: ["success", "target_id"]
        )
    )
  end

  @impl true
  def call(conn, arguments) do
    with {:ok, goal_id} <- Helpers.decode_id(arguments["goal_id"]),
         {:ok, kpi_id} <- Helpers.decode_optional_id(arguments["kpi_id"]),
         {:ok, entry_id} <- Helpers.decode_optional_id(arguments["baseline_entry_id"]),
         {:ok, %{success: true, target_id: target_id}} <-
           GoalCreateTarget.call(conn, %{
             goal_id: goal_id,
             name: arguments["name"],
             kpi_id: kpi_id,
             baseline_entry_id: entry_id,
             percentage_change: arguments["percentage_change"],
             start_value: arguments["start_value"],
             target_value: arguments["target_value"],
             unit: arguments["unit"]
           }) do
      {:ok, %{success: true, target_id: Paths.target_id(target_id)}}
    end
  end
end
