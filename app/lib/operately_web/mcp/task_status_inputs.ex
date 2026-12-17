defmodule OperatelyWeb.Mcp.TaskStatusInputs do
  alias Operately.Tasks.Status
  alias OperatelyWeb.Mcp.Catalog.JsonSchema

  def statuses_schema do
    workflow_colors = Enum.map(Status.valid_colors(), &Atom.to_string/1)
    display_colors = Enum.map(Status.display_colors(), &Atom.to_string/1)

    JsonSchema.array(
      JsonSchema.object(
        %{
          "id" => JsonSchema.string("The stable status ID."),
          "label" => JsonSchema.string("The display label."),
          "color" => JsonSchema.string("Workflow type: gray for not started, blue for in progress, green for done, red for canceled.", enum: workflow_colors),
          "display_color" => JsonSchema.nullable(JsonSchema.string("Optional visual override. Use null to restore the workflow color.", enum: [nil | display_colors])),
          "index" => JsonSchema.integer("The zero-based workflow order.", minimum: 0),
          "value" => JsonSchema.string("The stable status value."),
          "closed" => JsonSchema.boolean("Whether tasks in this status are closed.")
        },
        required: ["id", "label", "color", "index", "value", "closed"]
      )
    )
  end
end
