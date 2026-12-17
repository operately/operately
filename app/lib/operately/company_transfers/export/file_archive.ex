defmodule Operately.CompanyTransfers.Export.FileArchive do
  @moduledoc """
  Builds the export ZIP package with `data.json` and discovered blob payloads.

  The package already knows which blob rows are relevant and which package paths
  they should occupy. This module downloads those blob payloads into a staging
  area and creates the final ZIP structure:

      operately.zip
      ├── data.json
      └── files/...
  """

  require Logger
  import Ecto.Query

  alias Operately.Blobs.Blob
  alias Operately.CompanyTransfers.BlobIO
  alias Operately.CompanyTransfers.Package.Archive
  alias Operately.Repo

  def create!(zip_path, json_path, files) when is_binary(zip_path) and is_binary(json_path) and is_list(files) do
    staging_root = Path.join(Path.dirname(zip_path), ".blob-export-#{System.unique_integer([:positive])}")

    try do
      blobs_by_id = load_blobs_by_id(files)

      entries =
        [%{path: "data.json", source_path: json_path}] ++
          Enum.flat_map(files, fn %{"blob_id" => blob_id, "path" => relative_path} ->
            blob = fetch_blob!(blobs_by_id, blob_id)
            source_path = Path.join(staging_root, relative_path)
            File.mkdir_p!(Path.dirname(source_path))

            case BlobIO.download_to_path(blob, source_path) do
              :ok ->
                [%{path: archive_path(relative_path), source_path: source_path}]

              {:error, reason} ->
                Logger.warning("Skipping blob #{blob_id} during export: storage file unavailable (#{inspect(reason)})")
                []
            end
          end)

      Archive.create!(zip_path, entries)
    after
      File.rm_rf!(staging_root)
    end
  end

  defp load_blobs_by_id([]), do: %{}

  defp load_blobs_by_id(files) do
    blob_ids = files |> Enum.map(fn %{"blob_id" => id} -> Ecto.UUID.cast!(id) end) |> Enum.uniq()

    from(b in Blob, where: b.id in ^blob_ids)
    |> Repo.all()
    |> Map.new(&{&1.id, &1})
  end

  defp fetch_blob!(blobs_by_id, blob_id) do
    case Map.fetch(blobs_by_id, Ecto.UUID.cast!(blob_id)) do
      {:ok, blob} -> blob
      :error -> raise Ecto.NoResultsError, queryable: from(b in Blob, where: b.id == ^blob_id)
    end
  end

  defp archive_path(relative_path) do
    Path.join("files", relative_path)
  end
end
