defmodule Operately.CompanyTransfers.Import.Validator.Files do
  alias Operately.CompanyTransfers.Import.Package
  alias Operately.CompanyTransfers.Import.Validator.Error

  def validate(errors, %Package{manifest: manifest, files: files}) do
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
      [
        Error.new("file_count_mismatch", "Manifest files_count does not match package files", %{
          "expected" => expected,
          "actual" => actual
        })
        | errors
      ]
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
      [
        Error.new("invalid_file_entries", "Package contains invalid file entries", %{
          "paths" => invalid_paths
        })
        | errors
      ]
    end
  end

  defp valid_file_entry?(%{"blob_id" => blob_id, "path" => path}) when is_binary(blob_id) and is_binary(path) do
    not String.starts_with?(path, "/") and not String.contains?(path, "../")
  end

  defp valid_file_entry?(_), do: false
end
