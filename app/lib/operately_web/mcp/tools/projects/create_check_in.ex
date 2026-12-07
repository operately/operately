defmodule OperatelyWeb.Mcp.Tools.Projects.CreateCheckIn do
  use OperatelyWeb.Mcp.Tool

  alias OperatelyWeb.Api.Projects.CreateCheckIn, as: ProjectCreateCheckIn
  alias Operately.RichContent.FromMarkdown
  alias OperatelyWeb.Mcp.Helpers

  @valid_statuses ["on_track", "caution", "off_track"]

  @impl true
  def definition do
    Definition.new!(
      name: "create_project_check_in",
      title: "Create Project Check-In",
      description: "Creates a project check-in. Publishing notifies eligible project reviewers and contributors when both notification options are omitted.",
      company_mode: :resource_derived,
      required_scopes: ["mcp:write"],
      safety_classification: :write,
      sort_order: 111,
      annotations: write_annotations(),
      security_schemes: write_security_schemes(),
      discovery_metadata: %{"category" => "projects"},
      examples: [
        %{
          "title" => "Publish a check-in and notify project contributors",
          "arguments" => %{
            "project_id" => "roadmap-project--abc123",
            "status" => "on_track",
            "content" => "We shipped the first milestone."
          }
        },
        %{
          "title" => "Publish a check-in and notify selected people",
          "arguments" => %{
            "project_id" => "roadmap-project--abc123",
            "status" => "caution",
            "content" => "Need help unblocking the release.",
            "notify_person_ids" => ["person_123"],
            "notify_everyone" => false
          }
        },
        %{
          "title" => "Publish a check-in without automatic contributor notifications",
          "arguments" => %{
            "project_id" => "roadmap-project--abc123",
            "status" => "on_track",
            "content" => "The release is complete.",
            "notify_everyone" => false
          }
        }
      ],
      input_schema:
        JsonSchema.object(
          %{
            "project_id" => JsonSchema.string("The project identifier."),
            "status" => JsonSchema.string("The project status for this check-in.", enum: @valid_statuses),
            "post_as_draft" => JsonSchema.boolean("Save as a draft instead of publishing. Defaults to false."),
            "scheduled_at" => JsonSchema.string("Schedule publication at an ISO 8601 instant with an explicit timezone offset.", format: "date-time"),
            "content" => JsonSchema.string("Plain text or simple markdown content for the check-in."),
            "notify_person_ids" =>
              JsonSchema.array(
                JsonSchema.string("A person identifier."),
                description: "Notify only these people when provided without notify_everyone: true. An empty list opts out of automatic contributor notifications."
              ),
            "notify_everyone" =>
              JsonSchema.boolean("When true, notify eligible project contributors. When both notification options are omitted, contributors are notified by default. Set false to opt out.")
          },
          required: ["project_id", "status", "content"]
        ),
      output_schema:
        JsonSchema.object(
          %{
            "check_in" => JsonSchema.any_object("The created project check-in.")
          },
          required: ["check_in"]
        )
    )
  end

  @impl true
  def call(conn, %{"project_id" => project_id, "status" => status, "content" => content} = arguments) do
    with {:ok, project_id} <- Helpers.decode_id(project_id),
         {:ok, rich_content} <- FromMarkdown.to_rich_text(content),
         {:ok, publishing_inputs} <- Helpers.decode_creation_publishing_inputs(arguments),
         {:ok, notification_inputs} <- decode_notification_inputs(arguments) do
      ProjectCreateCheckIn.call(
        conn,
        Map.merge(
          %{
            project_id: project_id,
            status: status,
            description: rich_content
          },
          Map.merge(notification_inputs, publishing_inputs)
        )
      )
    end
  end

  defp decode_notification_inputs(arguments) do
    if Map.has_key?(arguments, "notify_person_ids") or Map.has_key?(arguments, "notify_everyone") do
      Helpers.decode_notification_inputs(arguments)
    else
      {:ok, %{subscriber_ids: [], send_notifications_to_everyone: true}}
    end
  end
end
