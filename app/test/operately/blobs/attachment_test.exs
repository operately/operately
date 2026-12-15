defmodule Operately.Blobs.AttachmentTest do
  use Operately.DataCase

  alias Operately.Blobs.Attachment

  test "a blob can have multiple parents but only one link to each parent" do
    ctx = Factory.setup(%{}) |> Factory.add_blob(:blob)
    attrs = %{blob_id: ctx.blob.id, resource_type: "document", resource_id: Ecto.UUID.generate()}

    assert {:ok, _} = Repo.insert(Attachment.changeset(attrs))
    assert {:error, changeset} = Repo.insert(Attachment.changeset(attrs))
    assert changeset.errors[:blob_id]
    assert {:ok, _} = Repo.insert(Attachment.changeset(%{attrs | resource_id: Ecto.UUID.generate()}))

    Repo.delete!(ctx.blob)
    assert Repo.aggregate(Attachment, :count) == 0
  end
end
