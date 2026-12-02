defmodule Operately.CompanyTransfers.BlobIO do
  @moduledoc """
  Transfer-facing wrapper around blob storage reads and writes.

  Company transfer code works with staged files on disk. This module keeps the
  blob-storage operations in one place so export/import code does not need to
  talk to low-level blob modules directly.
  """

  require Logger

  alias Operately.Repo
  alias Operately.Blobs
  alias Operately.Blobs.Blob
  alias Operately.Blobs.S3Http
  alias Operately.Companies.Company
  alias Operately.People.Person

  def create_and_upload_company_file(%Company{} = company, %Person{} = author, source_path, content_type) do
    Blobs.upload_file_to_blob(company, author, source_path, content_type)
  end

  def upload_to_blob(%Blob{} = blob, source_path) do
    # Imported rows retain their exported status, but these bytes are a new upload.
    with {:ok, blob} <- blob |> Ecto.Changeset.change(status: :pending) |> Repo.update(),
         {:ok, blob} <- Operately.Blobs.Upload.upload(blob, source_path) do
      finalize_imported_upload(blob)
    end
  end

  defp finalize_imported_upload(blob) do
    case Blobs.finalize_upload(blob) do
      {:ok, blob} ->
        {:ok, blob}

      {:error, _reason} = error ->
        case delete(blob) do
          :ok -> :ok
          {:error, reason} -> Logger.warning("Failed to delete imported blob #{blob.id} after verification failed: #{inspect(reason)}")
        end

        error
    end
  end

  def download_to_path(%Blob{} = blob, dest_path) do
    Blobs.download_blob_to_file(blob, dest_path)
  end

  def delete(%Blob{} = blob) do
    case blob.storage_type do
      :local ->
        blob
        |> Blob.path()
        |> then(&Path.join("/media", &1))
        |> File.rm()
        |> case do
          :ok -> :ok
          {:error, :enoent} -> :ok
          {:error, reason} -> {:error, reason}
        end

      :s3 ->
        blob
        |> Blob.path()
        |> S3Http.delete_object()
    end
  end
end
