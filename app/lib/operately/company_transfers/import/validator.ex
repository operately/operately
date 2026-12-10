defmodule Operately.CompanyTransfers.Import.Validator do
  @moduledoc """
  Validates whether a package can be imported by the current Operately instance.
  """

  alias Operately.CompanyTransfers.Import.Package
  alias Operately.CompanyTransfers.Package.Limits

  @resource_deletion_actions ~w(resource_hub_document_deleted resource_hub_file_deleted resource_hub_folder_deleted resource_hub_link_deleted)
  @actions_requiring_node ~w(
    resource_hub_document_commented resource_hub_document_inline_thread_resolution_changed
    resource_hub_document_created resource_hub_document_edited resource_hub_document_version_restored
    resource_hub_document_public_sharing_changed
    resource_hub_file_commented resource_hub_file_edited
    resource_hub_folder_created resource_hub_folder_renamed resource_hub_folder_copied
    resource_hub_link_commented resource_hub_link_created resource_hub_link_edited
  )

  def validate(%Package{} = package) do
    []
    |> validate_package_limits(package)
    |> validate_company_row(package)
    |> validate_account_emails(package)
    |> validate_project_discussions(package)
    |> validate_goal_discussions(package)
    |> validate_resource_activities(package)
    |> validate_message_authors(package)
    |> validate_goal_update_authors(package)
    |> validate_files(package)
    |> Enum.reverse()
    |> case do
      [] -> :ok
      errors -> {:error, errors}
    end
  end

  defp validate_package_limits(errors, %Package{} = package) do
    errors
    |> validate_count_limit(:max_tables_count, length(package.tables))
    |> validate_count_limit(:max_rows_count, rows_count(package))
    |> validate_count_limit(:max_files_count, length(package.files))
  end

  defp validate_count_limit(errors, limit, value) do
    case Limits.validate_value(limit, value) do
      :ok ->
        errors

      {:error, {:package_limit_exceeded, ^limit, max, actual}} ->
        [error("package_limit_exceeded", "Package exceeds configured import limit", %{
           "limit" => Atom.to_string(limit),
           "max" => max,
           "actual" => actual
         }) | errors]
    end
  end

  defp rows_count(%Package{} = package) do
    Enum.reduce(package.tables, 0, fn table, count ->
      count + length(Map.get(table, "rows", []))
    end)
  end

  defp validate_company_row(errors, %Package{} = package) do
    case Package.company_rows(package) do
      [_company_row] ->
        errors

      company_rows ->
        [error("invalid_company_count", "Package must contain exactly one company row", %{
           "count" => length(company_rows)
         }) | errors]
    end
  end

  defp validate_account_emails(errors, %Package{} = package) do
    duplicate_emails =
      package
      |> Package.account_rows()
      |> Enum.map(&normalized_email/1)
      |> Enum.reject(&is_nil/1)
      |> Enum.frequencies()
      |> Enum.filter(fn {_email, count} -> count > 1 end)
      |> Enum.map(&elem(&1, 0))

    if duplicate_emails == [] do
      errors
    else
      [error("duplicate_account_emails", "Package contains duplicate account emails", %{
         "emails" => duplicate_emails
       }) | errors]
    end
  end

  defp validate_project_discussions(errors, package) do
    if legacy_project_threads?(package) or unresolved_discussions?(package, "project_id", ["project_discussion_submitted"]) do
      [error("unsupported_project_discussions", "Package contains legacy project discussions or unresolved discussion references", %{}) | errors]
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

    if unresolved_discussions?(package, "goal_id", ["goal_discussion_creation", "goal_discussion_editing"], activity_ids) do
      [error("unsupported_goal_discussions", "Package contains legacy goal discussions or unresolved discussion references", %{}) | errors]
    else
      errors
    end
  end

  defp unresolved_discussions?(package, owner_key, actions, activity_ids \\ nil) do
    discussions =
      for %{"id" => discussion_id, ^owner_key => owner_id} <- Package.table_rows(package, "messages"),
          is_binary(discussion_id) and is_binary(owner_id),
          into: MapSet.new(),
          do: {owner_id, discussion_id}

    package
    |> Package.table_rows("activities")
    |> Enum.filter(&(&1["action"] in actions))
    |> Enum.any?(fn
      %{"action" => "goal_discussion_creation", "comment_thread_id" => id} when not is_nil(id) -> true
      %{"content" => %{^owner_key => owner_id, "discussion_id" => id}} -> not MapSet.member?(discussions, {owner_id, id})
      # A legacy edit can outlive its creation activity, leaving no discussion to migrate.
      %{"action" => "goal_discussion_editing", "content" => %{"goal_id" => goal_id, "activity_id" => id}} ->
        not valid_uuid?(goal_id) or not valid_uuid?(id) or MapSet.member?(activity_ids, id)

      _ -> true
    end)
  end

  defp validate_message_authors(errors, %Package{} = package) do
    validate_author_references(
      errors,
      package,
      "messages",
      "invalid_message_authors",
      "Package contains discussions without a valid author"
    )
  end

  defp validate_resource_activities(errors, package) do
    node_ids = for %{"id" => id} <- Package.table_rows(package, "resource_nodes"), is_binary(id), into: MapSet.new(), do: id
    activities = Package.table_rows(package, "activities")

    if Enum.any?(activities, &stale_resource_activity?(&1, node_ids)) do
      [error("unsupported_resource_activities", "Package contains obsolete resource activities or missing resource nodes", %{}) | errors]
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

  defp validate_goal_update_authors(errors, %Package{} = package) do
    validate_author_references(
      errors,
      package,
      "goal_updates",
      "invalid_goal_update_authors",
      "Package contains goal check-ins without a valid author"
    )
  end

  defp validate_author_references(errors, %Package{} = package, table_name, code, message) do
    invalid_row_ids =
      package
      |> Package.table_rows(table_name)
      |> Enum.reject(&valid_author?(table_name, &1))
      |> Enum.map(&row_identifier/1)

    if invalid_row_ids == [] do
      errors
    else
      [error(code, message, %{"row_ids" => invalid_row_ids}) | errors]
    end
  end

  # Removing a pending member can clear the author of a published project or goal discussion.
  defp valid_author?("messages", %{"author_id" => nil, "state" => "published"} = message) do
    valid_uuid?(message["project_id"]) or valid_uuid?(message["goal_id"])
  end

  defp valid_author?(_table_name, row), do: valid_uuid?(Map.get(row, "author_id"))

  defp validate_files(errors, %Package{manifest: manifest, files: files}) do
    errors
    |> validate_files_count(manifest, files)
    |> validate_file_entries(files)
  end

  defp validate_files_count(errors, manifest, files) do
    expected = manifest["files_count"] || 0
    actual = length(files)

    if expected == actual do
      errors
    else
      [error("file_count_mismatch", "Manifest files_count does not match package files", %{
         "expected" => expected,
         "actual" => actual
       }) | errors]
    end
  end

  defp validate_file_entries(errors, files) do
    invalid_paths =
      files
      |> Enum.filter(&(not valid_file_entry?(&1)))
      |> Enum.map(&Map.get(&1, "path"))

    if invalid_paths == [] do
      errors
    else
      [error("invalid_file_entries", "Package contains invalid file entries", %{
         "paths" => invalid_paths
       }) | errors]
    end
  end

  defp normalized_email(%{"email" => email}) when is_binary(email) do
    email |> String.trim() |> String.downcase()
  end

  defp normalized_email(_), do: nil

  defp valid_uuid?(value) when is_binary(value) do
    match?({:ok, _}, Ecto.UUID.cast(value))
  end

  defp valid_uuid?(_), do: false

  defp row_identifier(%{"id" => id}) when is_binary(id), do: id
  defp row_identifier(_), do: "<missing id>"

  defp valid_file_entry?(%{"blob_id" => blob_id, "path" => path}) when is_binary(blob_id) and is_binary(path) do
    not String.starts_with?(path, "/") and not String.contains?(path, "../")
  end

  defp valid_file_entry?(_), do: false

  defp error(code, message, details) do
    %{
      "code" => code,
      "message" => message,
      "details" => details
    }
  end
end
