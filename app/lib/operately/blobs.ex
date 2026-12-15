defmodule Operately.Blobs do
  import Ecto.Query, warn: false
  alias Operately.Repo

  alias Operately.Blobs.Blob
  alias Operately.People.{Account, Person}

  def list_blobs do
    Repo.all(Blob)
  end

  def get_blob!(id), do: Repo.get!(Blob, id)

  def get_for_download(%Account{} = account, id) do
    active_company_ids =
      account
      |> Ecto.assoc(:people)
      |> Person.scope_active()
      |> select([person], person.company_id)

    from(blob in Blob,
      where: blob.id == ^id,
      where:
        (blob.purpose == :company_file and blob.company_id in subquery(active_company_ids)) or
          (blob.purpose == :company_transfer_import_artifact and blob.account_id == ^account.id)
    )
    |> Repo.one()
  end

  def claim_files(person, files, statuses \\ [:uploaded]) do
    ids = Enum.flat_map(files, fn file -> [file.blob_id, file[:preview_blob_id]] end)
    claim_for_attachment(person, Enum.reject(ids, &is_nil/1), statuses)
  end

  @doc """
  Reserves fresh company uploads inside the parent transaction. File and avatar
  writers must finalize any pending uploads before committing.
  """
  def claim_for_attachment(person, blob_ids, statuses \\ [:uploaded]) do
    blob_ids = blob_ids |> Enum.map(&Ecto.UUID.cast!/1) |> Enum.uniq()

    blobs =
      from(b in Blob,
        where: b.id in ^blob_ids,
        where: b.company_id == ^person.company_id and b.author_id == ^person.id,
        where: b.purpose == :company_file and b.attachment_state == :fresh and b.status in ^statuses,
        order_by: b.id,
        lock: "FOR UPDATE"
      )
      |> Repo.all()

    if length(blobs) == length(blob_ids) do
      Repo.update_all(from(b in Blob, where: b.id in ^blob_ids), set: [attachment_state: :claimed])
      {:ok, Map.new(blobs, &{&1.id, %{&1 | attachment_state: :claimed}})}
    else
      {:error, :not_found}
    end
  end

  @doc """
  Serializes stored-byte writes and upload finalization using the persisted blob.
  The lock is held until the surrounding transaction commits.
  """
  def with_locked_blob(id, callback) do
    result =
      Repo.transaction(fn ->
        case Repo.one(from b in Blob, where: b.id == ^id, lock: "FOR UPDATE") do
          nil -> {:error, :not_found}
          blob -> callback.(blob)
        end
      end)

    case result do
      {:ok, result} -> result
      {:error, _reason} = error -> error
    end
  end

  def create_blob(attrs \\ %{}) do
    %Blob{}
    |> Blob.changeset(attrs)
    |> mark_new_upload()
    |> Repo.insert()
  end

  defp mark_new_upload(changeset) do
    case Ecto.Changeset.apply_changes(changeset) do
      %Blob{purpose: :company_file, status: :pending} -> Ecto.Changeset.put_change(changeset, :attachment_state, :fresh)
      _ -> changeset
    end
  end

  def update_blob(%Blob{} = blob, attrs) do
    blob
    |> Blob.changeset(attrs)
    |> Repo.update()
  end

  def delete_blob(%Blob{} = blob) do
    Repo.delete(blob)
  end

  def change_blob(%Blob{} = blob, attrs \\ %{}) do
    Blob.changeset(blob, attrs)
  end

  def finalize_upload(%Blob{} = blob), do: Operately.Blobs.FinalizeUpload.run(blob)

  defdelegate get_signed_get_url(blob, disposition), to: Operately.Blobs.SignedUrls
  defdelegate get_signed_get_url(blob, disposition, filename), to: Operately.Blobs.SignedUrls
  defdelegate get_signed_upload_url(blob), to: Operately.Blobs.SignedUrls
  defdelegate upload_file_to_blob(company, author, file_path, content_type), to: Operately.Blobs.Upload
  defdelegate download_blob_to_file(blob, dest_path), to: Operately.Blobs.Download, as: :download
end
