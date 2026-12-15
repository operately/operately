defmodule Operately.Support.Factory.Blobs do
  def add_blob(ctx, testid, author_name \\ :creator) do
    author = Map.fetch!(ctx, author_name)
    company = Map.fetch!(ctx, :company)

    blob = Operately.BlobsFixtures.blob_fixture(%{author_id: author.id, company_id: company.id})
    if blob.storage_type == :local, do: Operately.BlobsFixtures.store_blob!(blob)
    Map.put(ctx, testid, blob)
  end

  def attach_blob(ctx, blob_name, resource_type, resource_name) do
    blob = Map.fetch!(ctx, blob_name)
    resource = Map.fetch!(ctx, resource_name)
    {:ok, uploaded} = Operately.Blobs.finalize_upload(blob)
    claimed = uploaded |> Ecto.Changeset.change(attachment_state: :claimed) |> Operately.Repo.update!()

    Operately.Blobs.Attachment.changeset(%{blob_id: claimed.id, resource_type: resource_type, resource_id: resource.id})
    |> Operately.Repo.insert!()

    Map.put(ctx, blob_name, claimed)
  end
end
