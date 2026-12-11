defmodule Operately.CompanyTransfers.Import.Validator.ActivityReferences do
  alias Operately.CompanyTransfers.Import.Package
  alias Operately.CompanyTransfers.Import.Validator.Error

  @resource_deletion_actions ~w(resource_hub_document_deleted resource_hub_file_deleted resource_hub_folder_deleted resource_hub_link_deleted)
  @actions_requiring_node ~w(
    resource_hub_document_commented resource_hub_document_inline_thread_resolution_changed
    resource_hub_document_created resource_hub_document_edited resource_hub_document_version_restored
    resource_hub_document_public_sharing_changed
    resource_hub_file_commented resource_hub_file_edited
    resource_hub_folder_created resource_hub_folder_renamed resource_hub_folder_copied
    resource_hub_link_commented resource_hub_link_created resource_hub_link_edited
  )

  def validate(errors, package) do
    errors
    |> validate_project_discussions(package)
    |> validate_goal_discussions(package)
    |> validate_resource_activities(package)
  end

  defp validate_project_discussions(errors, package) do
    if legacy_project_threads?(package) or unresolved_discussions?(package, "project_id", &(&1["action"] == "project_discussion_submitted")) do
      [Error.new("unsupported_project_discussions", "Package contains legacy project discussions or unresolved discussion references", %{}) | errors]
    else
      errors
    end
  end

  defp legacy_project_threads?(package) do
    package
    |> Package.table_rows("comment_threads")
    |> Enum.any?(&(&1["parent_type"] == "project"))
  end

  defp validate_goal_discussions(errors, package) do
    activity_ids = MapSet.new(Package.table_rows(package, "activities"), & &1["id"])

    if unresolved_discussions?(package, "goal_id", &goal_discussion_activity?/1, activity_ids) do
      [Error.new("unsupported_goal_discussions", "Package contains legacy goal discussions or unresolved discussion references", %{}) | errors]
    else
      errors
    end
  end

  defp goal_discussion_activity?(%{"action" => "discussion_editing", "content" => %{"goal_id" => id}}), do: not is_nil(id)
  defp goal_discussion_activity?(activity), do: activity["action"] in ["goal_discussion_creation", "goal_discussion_editing"]

  defp unresolved_discussions?(package, owner_key, discussion_activity?, activity_ids \\ nil) do
    discussions =
      for %{"id" => discussion_id, ^owner_key => owner_id} <- Package.table_rows(package, "messages"),
          is_binary(discussion_id) and is_binary(owner_id),
          into: MapSet.new(),
          do: {owner_id, discussion_id}

    package
    |> Package.table_rows("activities")
    |> Enum.filter(discussion_activity?)
    |> Enum.any?(fn
      %{"action" => "goal_discussion_creation", "comment_thread_id" => id} when not is_nil(id) ->
        true

      %{"content" => %{^owner_key => owner_id, "discussion_id" => id}} ->
        not MapSet.member?(discussions, {owner_id, id})

      # A legacy edit can outlive its creation activity, leaving no discussion to migrate.
      %{"action" => action, "content" => %{"goal_id" => goal_id, "activity_id" => id}} when action in ["goal_discussion_editing", "discussion_editing"] ->
        not valid_uuid?(goal_id) or not valid_uuid?(id) or MapSet.member?(activity_ids, id)

      _ ->
        true
    end)
  end

  defp validate_resource_activities(errors, package) do
    node_ids = for %{"id" => id} <- Package.table_rows(package, "resource_nodes"), is_binary(id), into: MapSet.new(), do: id
    activities = Package.table_rows(package, "activities")

    if Enum.any?(activities, &stale_resource_activity?(&1, node_ids)) do
      [Error.new("unsupported_resource_activities", "Package contains obsolete resource activities or missing resource nodes", %{}) | errors]
    else
      errors
    end
  end

  defp stale_resource_activity?(%{"action" => action}, _node_ids) when action in @resource_deletion_actions, do: true

  defp stale_resource_activity?(activity, node_ids) do
    action = activity["action"]
    content = if is_map(activity["content"]), do: activity["content"], else: %{}
    node_id = content["node_id"]

    requires_node =
      action in @actions_requiring_node or
        (action == "resource_hub_parent_folder_edited" and content["resource_type"] in ~w(document file folder link))

    ((not is_nil(node_id) or requires_node) and not MapSet.member?(node_ids, node_id)) or
      (action == "resource_hub_file_created" and not live_upload?(content["files"], node_ids))
  end

  defp live_upload?([_ | _] = files, node_ids) do
    Enum.all?(files, fn
      %{"node_id" => node_id} -> MapSet.member?(node_ids, node_id)
      _ -> false
    end)
  end

  defp live_upload?(_files, _node_ids), do: false

  defp valid_uuid?(value) when is_binary(value) do
    match?({:ok, _}, Ecto.UUID.cast(value))
  end

  defp valid_uuid?(_), do: false
end
