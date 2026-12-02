defmodule Operately.Blobs.Upload do
  @moduledoc """
  Handles uploading files to blob storage (local or S3).
  """

  alias Operately.Billing
  alias Operately.Blobs.Blob

  @doc """
  Uploads a file from the server filesystem to blob storage.
  Creates a blob record, uploads the file, and marks it as uploaded.

  Returns {:ok, blob} on success.
  """
  def upload_file_to_blob(company, author, file_path, content_type) do
    company = Operately.Companies.get_company!(company.id)
    filename = Path.basename(file_path)
    file_size = File.stat!(file_path).size
    previous_storage_usage = Billing.company_storage_bytes(company)

    with {:ok, blob} <-
           Operately.Blobs.create_blob(%{
             purpose: :company_file,
             company_id: company.id,
             author_id: author.id,
             status: :pending,
             filename: filename,
             size: file_size,
             content_type: content_type
           }),
         {:ok, blob} <- upload(blob, file_path),
         {:ok, blob} <- Operately.Blobs.finalize_upload(blob) do
      Billing.maybe_enqueue_near_limit_warning_email(company, :storage_bytes, previous_storage_usage, current_usage: Billing.company_storage_bytes(company))

      {:ok, blob}
    end
  end

  @doc """
  Uploads a file to blob storage for an existing blob record.
  """
  def upload(blob = %Blob{}, source_path) do
    handler(blob).upload(blob, source_path)
  end

  defp handler(blob) do
    case blob.storage_type do
      :s3 -> Operately.Blobs.Upload.S3
      :local -> Operately.Blobs.Upload.Local
      _ -> raise ArgumentError, "Unknown storage type #{inspect(blob.storage_type)}"
    end
  end

  defmodule Local do
    @moduledoc """
    Handles uploading files to local filesystem storage.
    """

    alias Operately.Blobs.Blob

    def upload(%Blob{} = blob, source_path) do
      upload_path(Blob.path(blob), source_path)
    end

    def upload_path(path, source_path) do
      with {:ok, id} <- blob_id(path) do
        Operately.Blobs.with_locked_blob(id, fn blob ->
          cond do
            blob.storage_type != :local or Blob.path(blob) != path -> {:error, :not_found}
            blob.status != :pending -> {:error, :invalid_status}
            true -> copy_file(blob, source_path)
          end
        end)
      else
        :error -> {:error, :not_found}
      end
    end

    defp copy_file(blob, source_path) do
      dest_path = Path.join("/media", Blob.path(blob))
      File.mkdir_p!(Path.dirname(dest_path))
      File.cp!(source_path, dest_path)
      {:ok, blob}
    end

    defp blob_id(<<_company_id::binary-size(36), "-", id::binary-size(36)>>), do: Ecto.UUID.cast(id)

    defp blob_id("company-transfer-import-artifacts/" <> rest) do
      case String.split(rest, "/") do
        [_account_id, id] -> Ecto.UUID.cast(id)
        _ -> :error
      end
    end

    defp blob_id(_path), do: :error
  end

  defmodule S3 do
    @moduledoc """
    Handles uploading files to S3 storage.
    """

    alias Operately.Blobs.Blob
    alias Operately.Blobs.S3Http

    def upload(%Blob{} = blob, source_path) do
      path = Blob.path(blob)
      content_length = File.stat!(source_path).size

      headers = [
        {"Content-Type", blob.content_type},
        {"Content-Length", Integer.to_string(content_length)}
      ]

      case S3Http.put_file(path, source_path, headers) do
        :ok -> {:ok, blob}
        {:error, reason} -> {:error, reason}
      end
    end
  end
end
