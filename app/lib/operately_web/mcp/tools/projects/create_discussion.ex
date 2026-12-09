defmodule OperatelyWeb.Mcp.Tools.Projects.CreateDiscussion do
  use OperatelyWeb.Mcp.Tool

  alias OperatelyWeb.Api.Projects.Discussions.Create, as: ProjectCreateDiscussion
  alias OperatelyWeb.Mcp.Helpers

  @impl true
  def definition do
    Definition.new!(
      name: "create_project_discussion",
      title: "Create Project Discussion",
      description: "Creates a project discussion. It publishes immediately by default. Use post_as_draft to save a draft or scheduled_at to schedule publication.",
      company_mode: :resource_derived,
      required_scopes: ["mcp:write"],
      safety_classification: :write,
      sort_order: 133,
      annotations: write_annotations(),
      security_schemes: write_security_schemes(),
      discovery_metadata: %{"category" => "projects"},
      examples: [
        %{
          "title" => "Start a project discussion",
          "arguments" => %{"project_id" => "project_123", "title" => "Kickoff", "content" => "Let us align on scope."}
        },
        %{
          "title" => "Save a project discussion draft",
          "arguments" => %{"project_id" => "project_123", "title" => "Planning", "content" => "Proposed agenda", "post_as_draft" => true}
        },
        %{
          "title" => "Start a discussion and notify everyone",
          "arguments" => %{
            "project_id" => "project_123",
            "title" => "Kickoff",
            "content" => "Let us align on scope.",
            "notify_everyone" => true
          }
        }
      ],
      input_schema:
        JsonSchema.object(
          %{
            "project_id" => JsonSchema.string("The project identifier."),
            "title" => JsonSchema.string("The discussion title."),
            "content" => JsonSchema.markdown("The discussion body in plain text or markdown."),
            "post_as_draft" => JsonSchema.boolean("Save as a draft.", default: false),
            "scheduled_at" => JsonSchema.string("Schedule publication at a future instant with an explicit timezone offset.", format: "date-time"),
            "notify_person_ids" =>
              JsonSchema.array(
                JsonSchema.string("A person identifier."),
                description: "Person IDs to notify on publication. An empty list opts out of automatic notifications unless notify_everyone is true."
              ),
            "notify_everyone" => JsonSchema.boolean("Enable the existing broadcast on publication. Defaults to true only when both notification options are omitted.")
          },
          required: ["project_id", "title", "content"]
        ),
      output_schema:
        JsonSchema.object(
          %{"discussion" => JsonSchema.any_object("The created discussion.")},
          required: ["discussion"]
        )
    )
  end

  @impl true
  def call(conn, %{"project_id" => project_id, "title" => title, "content" => content} = arguments) do
    with {:ok, project_id} <- Helpers.decode_id(project_id),
         {:ok, content} <- Helpers.markdown_to_rich_text(conn, content),
         {:ok, publishing_inputs} <- Helpers.decode_creation_publishing_inputs(arguments),
         {:ok, notification_inputs} <- Helpers.decode_posting_notification_inputs(arguments) do
      inputs =
        %{project_id: project_id, title: title, message: content}
        |> Map.merge(notification_inputs)
        |> Map.merge(publishing_inputs)

      ProjectCreateDiscussion.call(conn, inputs)
    end
  end
end
