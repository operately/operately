defmodule OperatelyWeb.Mcp.Tools.Projects.ListDiscussions do
  use OperatelyWeb.Mcp.Tool

  alias OperatelyWeb.Api.Projects.Discussions.List, as: ProjectDiscussionsList
  alias OperatelyWeb.Mcp.{CollaborationInputs, Helpers}

  @impl true
  def definition do
    Definition.new!(
      name: "list_project_discussions",
      title: "List Project Discussions",
      description: "Lists published discussions for one project. Set include_my_drafts to include your drafts and scheduled discussions.",
      company_mode: :resource_derived,
      required_scopes: ["mcp:read"],
      safety_classification: :read_only,
      sort_order: 47,
      annotations: read_annotations(),
      security_schemes: read_security_schemes(),
      discovery_metadata: %{"category" => "projects"},
      examples: [
        %{"title" => "List published discussions", "arguments" => %{"project_id" => "project_123"}},
        %{"title" => "Include my drafts and scheduled discussions", "arguments" => %{"project_id" => "project_123", "include_my_drafts" => true}}
      ],
      input_schema:
        JsonSchema.object(
          %{
            "project_id" => JsonSchema.string("The project identifier."),
            "include_my_drafts" => JsonSchema.boolean("Also return the caller's drafts and scheduled discussions.", default: false)
          },
          required: ["project_id"]
        ),
      output_schema:
        JsonSchema.object(
          %{
            "discussions" => JsonSchema.array(JsonSchema.any_object(), description: "The project discussions.")
          },
          required: ["discussions"]
        )
    )
  end

  @impl true
  def call(conn, %{"project_id" => project_id} = arguments) do
    with {:ok, project_id} <- Helpers.decode_id(project_id),
         {:ok, include_my_drafts} <- CollaborationInputs.boolean(Map.get(arguments, "include_my_drafts", false)) do
      ProjectDiscussionsList.call(conn, %{project_id: project_id, include_my_drafts: include_my_drafts})
    end
  end
end
