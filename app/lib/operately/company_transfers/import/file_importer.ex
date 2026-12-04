defmodule Operately.CompanyTransfers.Import.FileImporter do
  @moduledoc """
  Uploads package file payloads into destination blob storage during import.

  Relational import creates the destination `blobs` rows and the translation
  plan tells us which imported blob each package file belongs to. This module
  copies the extracted payload bytes into the destination storage backend and
  cleans up any already-uploaded files if a later upload fails.
  """

  require Logger

  alias Operately.Blobs
  alias Operately.CompanyTransfers.BlobIO
  alias Operately.CompanyTransfers.Import.Package

  def prepare(%Package{} = package, files_root, blob_id_map) do
    Enum.reduce_while(package.files, {:ok, []}, fn file, {:ok, uploads} ->
      case prepare_file(file, files_root, blob_id_map) do
        {:ok, upload} -> {:cont, {:ok, [upload | uploads]}}
        :skip -> {:cont, {:ok, uploads}}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
    |> case do
      {:ok, uploads} -> {:ok, Enum.reverse(uploads)}
      error -> error
    end
  end

  defp prepare_file(%{"blob_id" => source_blob_id, "path" => relative_path}, files_root, blob_id_map) do
    source_path = Path.join(files_root, relative_path)

    with blob_id when is_binary(blob_id) <- Map.get(blob_id_map, source_blob_id),
         true <- File.exists?(source_path) do
      {:ok, %{source_blob_id: source_blob_id, source_path: source_path, blob: Blobs.get_blob!(blob_id)}}
    else
      nil ->
        {:error, {:missing_file_blob_translation, source_blob_id}}

      false ->
        Logger.warning("Skipping file #{relative_path} during import: payload not present in package")
        :skip
    end
  end

  def upload(uploads), do: upload(uploads, [])

  defp upload([], _uploaded_blobs), do: :ok

  defp upload([file | remaining], uploaded_blobs) do
    case BlobIO.upload_to_blob(file.blob, file.source_path) do
      {:ok, blob} ->
        upload(remaining, [blob | uploaded_blobs])

      {:error, reason} ->
        cleanup_uploads(uploaded_blobs)
        {:error, {:file_upload_failed, file.source_blob_id, reason}}
    end
  end

  defp cleanup_uploads(uploaded_blobs) do
    Enum.each(uploaded_blobs, fn blob ->
      _ = BlobIO.delete(blob)
    end)
  end
end
