defmodule OperatelyWeb.Mcp.Tools.Projects.Resume do
  use OperatelyWeb.Mcp.Tool

  alias OperatelyWeb.Api.Projects.Resume, as: ProjectResume
  alias OperatelyWeb.Mcp.Helpers

  @impl true
  def definition do
    Definition.new!(
      name: "resume_project",
      title: "Resume Project",
      description: "Resumes one paused project and posts a resume message.",
      company_mode: :resource_derived,
      required_scopes: ["mcp:write"],
      safety_classification: :write,
      sort_order: 130,
      annotations: write_annotations(),
      security_schemes: write_security_schemes(),
      discovery_metadata: %{"category" => "projects"},
      examples: [
        %{
          "title" => "Resume a project",
          "arguments" => %{"project_id" => "project_123", "message" => "We can continue now."}
        },
        %{
          "title" => "Resume a project and notify selected people",
          "arguments" => %{
            "project_id" => "project_123",
            "message" => "We can continue now.",
            "notify_person_ids" => ["person_123"]
          }
        }
      ],
      input_schema:
        JsonSchema.object(
          %{
            "project_id" => JsonSchema.string("The project identifier."),
            "message" => JsonSchema.markdown("The resume message in plain text or markdown."),
            "notify_person_ids" =>
              JsonSchema.array(
                JsonSchema.string("A person identifier."),
                description: "Person IDs to notify on publication. An empty list opts out of automatic notifications unless notify_everyone is true."
              ),
            "notify_everyone" =>
              JsonSchema.boolean("Defaults to true only when both notification options are omitted. This announcement has no automatic broadcast recipients. Use notify_person_ids to notify people.")
          },
          required: ["project_id", "message"]
        ),
      output_schema:
        JsonSchema.object(
          %{"project" => JsonSchema.any_object("The resumed project.")},
          required: ["project"]
        )
    )
  end

  @impl true
  def call(conn, %{"project_id" => project_id, "message" => message} = arguments) do
    with {:ok, project_id} <- Helpers.decode_id(project_id),
         {:ok, message} <- Helpers.markdown_to_rich_text(conn, message),
         {:ok, notification_inputs} <- Helpers.decode_posting_notification_inputs(arguments) do
      ProjectResume.call(
        conn,
        Map.merge(
          %{
            project_id: project_id,
            message: message
          },
          notification_inputs
        )
      )
    end
  end
end
