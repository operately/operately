defmodule OperatelyWeb.Mcp.Tools.Projects.UpdateDiscussion do
  use OperatelyWeb.Mcp.Tool

  alias OperatelyWeb.Api.Projects.Discussions.Update, as: ProjectUpdateDiscussion
  alias OperatelyWeb.Mcp.Helpers

  @impl true
  def definition do
    Definition.new!(
      name: "update_project_discussion",
      title: "Update Project Discussion",
      description: "Edits a project discussion or changes its publication schedule. Omit title and content to keep them.",
      company_mode: :resource_derived,
      required_scopes: ["mcp:write"],
      safety_classification: :write,
      sort_order: 134,
      annotations: write_annotations(),
      security_schemes: write_security_schemes(),
      discovery_metadata: %{"category" => "projects"},
      examples: [
        %{
          "title" => "Schedule a project discussion draft",
          "arguments" => %{"discussion_id" => "discussion_123", "scheduled_at" => "2030-05-14T09:00:00-04:00"}
        },
        %{
          "title" => "Edit a project discussion",
          "arguments" => %{
            "discussion_id" => "discussion_123",
            "title" => "Updated title",
            "content" => "Updated body"
          }
        }
      ],
      input_schema:
        JsonSchema.object(
          %{
            "discussion_id" => JsonSchema.string("The project discussion identifier."),
            "state" => JsonSchema.string("Use draft to cancel scheduling or published to publish immediately.", enum: ["draft", "published"]),
            "scheduled_at" => JsonSchema.string("Schedule or reschedule publication at a future instant with an explicit timezone offset.", format: "date-time"),
            "title" => JsonSchema.string("The updated discussion title."),
            "content" => JsonSchema.markdown("The updated discussion body in plain text or markdown."),
            "notify_person_ids" =>
              JsonSchema.array(
                JsonSchema.string("A person identifier."),
                description: "Accepted for compatibility and ignored on update. Set recipients when creating the discussion."
              ),
            "notify_everyone" =>
              JsonSchema.boolean(
                "Accepted for compatibility and ignored on update. Set this option when creating the discussion."
              )
          },
          required: ["discussion_id"]
        ),
      output_schema:
        JsonSchema.object(
          %{"discussion" => JsonSchema.any_object("The updated discussion.")},
          required: ["discussion"]
        )
    )
  end

  @impl true
  def call(conn, %{"discussion_id" => discussion_id} = arguments) do
    with {:ok, discussion_id} <- Helpers.decode_id(discussion_id),
         {:ok, inputs} <- Helpers.decode_update_publishing_inputs(arguments),
         {:ok, inputs} <- Helpers.put_present(inputs, arguments, "title", :title),
         {:ok, inputs} <- Helpers.put_present(inputs, arguments, "content", :message, &Helpers.markdown_to_rich_text(conn, &1)),
         {:ok, notifications} <- Helpers.decode_notification_inputs(arguments) do
      ProjectUpdateDiscussion.call(conn, Map.merge(inputs, %{id: discussion_id, subscriber_ids: notifications.subscriber_ids}))
    end
  end
end
