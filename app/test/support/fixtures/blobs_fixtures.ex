defmodule Operately.BlobsFixtures do
  @moduledoc """
  This module defines test helpers for creating
  entities via the `Operately.Blobs` context.
  """

  @doc """
  Generate a blob.
  """
  def blob_fixture(attrs \\ %{}) do
    {:ok, blob} =
      attrs
      |> Enum.into(%{
        purpose: :company_file,
        filename: "some filename",
        status: :pending,
        storage_type: :local,
        size: 1024,
        content_type: "application/pdf"
      })
      |> Operately.Blobs.create_blob()

    blob
  end

  @doc "Stores matching bytes for a local blob in an isolated test."
  def store_blob!(blob, contents \\ nil) do
    path = Path.join("/media", Operately.Blobs.Blob.path(blob))
    contents = contents || :binary.copy(<<0>>, blob.size)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, contents)
    ExUnit.Callbacks.on_exit(fn -> File.rm(path) end)
    blob
  end
end
