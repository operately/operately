defmodule Operately.Blobs.FinalizeUpload do
  @moduledoc """
  Confirms that a pending blob has the declared number of stored bytes before
  making it visible to storage accounting.
  """

  alias Operately.Repo
  alias Operately.Blobs.Blob
  alias Operately.Blobs.S3Http

  def run(%Blob{} = blob) do
    Operately.Blobs.with_locked_blob(blob.id, &finalize/1)
  end

  defp finalize(%Blob{status: :uploaded} = blob), do: {:ok, blob}

  defp finalize(%Blob{status: :pending} = blob) do
    with :ok <- valid_declared_size(blob.size),
         {:ok, stored_size} <- stored_size(blob),
         :ok <- matching_size(blob.size, stored_size) do
      blob
      |> Ecto.Changeset.change(status: :uploaded, size: stored_size)
      |> Repo.update()
    end
  end

  defp finalize(%Blob{}), do: {:error, :invalid_status}

  defp valid_declared_size(size) when is_integer(size) and size >= 0, do: :ok
  defp valid_declared_size(_size), do: {:error, :invalid_upload}

  defp matching_size(size, size), do: :ok
  defp matching_size(_declared, _stored), do: {:error, :invalid_upload}

  defp stored_size(%Blob{storage_type: :local} = blob) do
    case File.lstat(Path.join("/media", Blob.path(blob))) do
      {:ok, %File.Stat{type: :regular, size: size}} when size >= 0 -> {:ok, size}
      {:ok, _} -> {:error, :invalid_upload}
      {:error, :enoent} -> {:error, :invalid_upload}
      {:error, reason} -> {:error, {:storage_error, reason}}
    end
  end

  defp stored_size(%Blob{storage_type: :s3} = blob) do
    case S3Http.object_size(Blob.path(blob)) do
      {:ok, size} when is_integer(size) and size >= 0 -> {:ok, size}
      {:error, reason} when reason in [:not_found, :invalid_metadata] -> {:error, :invalid_upload}
      {:error, reason} -> {:error, {:storage_error, reason}}
      _ -> {:error, :invalid_upload}
    end
  end
end
