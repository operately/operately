defmodule OperatelyWeb.Mcp.Tools.Kpis.ListCompanyKpis do
  use OperatelyWeb.Mcp.Tool

  alias OperatelyWeb.Api.Kpis.ListCompanyKpis, as: Api
  alias OperatelyWeb.Mcp.{CollaborationInputs, Helpers}

  @impl true
  def definition do
    Definition.new!(
      name: "list_company_kpis",
      title: "List Company KPIs",
      description: "Lists visible company KPIs with recent readings, champions, active measured goals and company Work Map pins.",
      company_mode: :authenticated,
      required_scopes: ["mcp:read"],
      safety_classification: :read_only,
      sort_order: 86,
      annotations: read_annotations(),
      security_schemes: read_security_schemes(),
      discovery_metadata: %{"category" => "kpis"},
      examples: [%{"title" => "Find revenue KPIs measuring active goals", "arguments" => %{"query" => "revenue", "has_active_goals" => true}}],
      input_schema:
        JsonSchema.object(%{
          "query" => JsonSchema.string("Search KPI names."),
          "space_id" => JsonSchema.string("Only include KPIs in this space."),
          "active_goal_id" => JsonSchema.string("Only include KPIs measuring this active goal."),
          "has_active_goals" => JsonSchema.boolean("Whether matching KPIs must measure a visible active goal."),
          "limit" => JsonSchema.integer("KPIs per page (1–100).", minimum: 1, default: 50),
          "offset" => JsonSchema.integer("Number of matching KPIs to skip.", minimum: 0, default: 0)
        }),
      output_schema:
        JsonSchema.object(
          %{
            "kpis" => JsonSchema.array(JsonSchema.any_object()),
            "total_count" => JsonSchema.integer("Matching KPIs before pagination."),
            "space_count" => JsonSchema.integer("Spaces containing matching KPIs."),
            "pinned_count" => JsonSchema.integer("Matching KPIs explicitly pinned to the company Work Map.")
          },
          required: ["kpis", "total_count", "space_count", "pinned_count"]
        )
    )
  end

  @impl true
  def call(conn, arguments) do
    with {:ok, inputs} <- Helpers.put_present(%{}, arguments, "space_id", :space_id, &Helpers.decode_id/1),
         {:ok, inputs} <- Helpers.put_present(inputs, arguments, "active_goal_id", :active_goal_id, &Helpers.decode_id/1),
         {:ok, inputs} <- Helpers.put_present(inputs, arguments, "query", :query, &CollaborationInputs.string/1),
         {:ok, inputs} <- Helpers.put_present(inputs, arguments, "has_active_goals", :has_active_goals, &CollaborationInputs.boolean/1),
         {:ok, inputs} <- Helpers.put_present(inputs, arguments, "limit", :limit, &CollaborationInputs.positive/1),
         {:ok, inputs} <- Helpers.put_present(inputs, arguments, "offset", :offset, &CollaborationInputs.nonnegative/1) do
      Api.call(conn, inputs)
    end
  end
end
