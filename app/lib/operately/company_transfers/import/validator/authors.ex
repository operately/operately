defmodule Operately.CompanyTransfers.Import.Validator.Authors do
  alias Operately.CompanyTransfers.Import.Package
  alias Operately.CompanyTransfers.Import.Validator.Error

  def validate(errors, package) do
    errors
    |> validate_message_authors(package)
    |> validate_goal_update_authors(package)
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
      [Error.new(code, message, %{"row_ids" => invalid_row_ids}) | errors]
    end
  end

  # Removing a pending member can clear the author of a published project or goal discussion.
  defp valid_author?("messages", %{"author_id" => nil, "state" => "published"} = message) do
    valid_uuid?(message["project_id"]) or valid_uuid?(message["goal_id"])
  end

  defp valid_author?(_table_name, row), do: valid_uuid?(Map.get(row, "author_id"))

  defp valid_uuid?(value) when is_binary(value) do
    match?({:ok, _}, Ecto.UUID.cast(value))
  end

  defp valid_uuid?(_), do: false

  defp row_identifier(%{"id" => id}) when is_binary(id), do: id
  defp row_identifier(_), do: "<missing id>"
end
