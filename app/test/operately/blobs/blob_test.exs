defmodule Operately.Blobs.BlobTest do
  use Operately.DataCase

  alias Operately.Blobs.Blob

  test "rejects negative sizes on creation and update" do
    assert Blob.changeset(%Blob{}, %{size: -1}).errors[:size]
    assert Blob.changeset(%Blob{size: 1}, %{size: -1}).errors[:size]
  end

  test "accepts zero and positive sizes" do
    assert Blob.changeset(%Blob{}, %{size: 0}).errors |> Keyword.get(:size) == nil
    assert Blob.changeset(%Blob{}, %{size: 1}).errors |> Keyword.get(:size) == nil
  end
end
