defmodule Operately.Data.Change135PurgeDeletedResourceActivities do
  import Ecto.Query
  alias Operately.Repo

  @deletion_actions ~w(resource_hub_document_deleted resource_hub_file_deleted resource_hub_folder_deleted resource_hub_link_deleted)
  @actions_requiring_node ~w(
    resource_hub_document_commented resource_hub_document_inline_thread_resolution_changed
    resource_hub_document_created resource_hub_document_edited resource_hub_document_version_restored
    resource_hub_document_public_sharing_changed
    resource_hub_file_commented resource_hub_file_edited
    resource_hub_folder_created resource_hub_folder_renamed resource_hub_folder_copied
    resource_hub_link_commented resource_hub_link_created resource_hub_link_edited
  )
  @uuid_pattern "(?i)^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$"

  def run do
    deletion_events = from a in "activities", where: a.action in ^@deletion_actions
    Repo.delete_all(deletion_events, timeout: :infinity)
    Repo.delete_all(orphaned_node_activities(), timeout: :infinity)
    Repo.delete_all(orphaned_uploads(), timeout: :infinity)
  end

  defp orphaned_node_activities do
    node_query =
      from n in "resource_nodes",
        where: n.id == fragment("substring(? ->> 'node_id' from ?)::uuid", parent_as(:activity).content, ^@uuid_pattern),
        select: 1

    from a in "activities",
      as: :activity,
      where:
        not is_nil(fragment("? ->> 'node_id'", a.content)) or a.action in ^@actions_requiring_node or
          (a.action == "resource_hub_parent_folder_edited" and fragment("? ->> 'resource_type' IN ('document', 'file', 'folder', 'link')", a.content)),
      where: not exists(node_query)
  end

  defp orphaned_uploads do
    from a in "activities",
      where: a.action == "resource_hub_file_created",
      where:
        fragment(
          """
          CASE WHEN jsonb_typeof(? -> 'files') = 'array' THEN
            jsonb_array_length(? -> 'files') = 0 OR EXISTS (
              SELECT 1 FROM jsonb_array_elements(? -> 'files') AS file_ref
              LEFT JOIN resource_nodes AS node ON node.id = substring(file_ref ->> 'node_id' from ?)::uuid
              WHERE node.id IS NULL
            )
          ELSE TRUE END
          """,
          a.content,
          a.content,
          a.content,
          ^@uuid_pattern
        )
  end
end
