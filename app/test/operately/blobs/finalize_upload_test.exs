defmodule Operately.Blobs.FinalizeUploadTest do
  use Operately.DataCase

  import Operately.BlobsFixtures
  import Mock

  alias Operately.Blobs
  alias Operately.Billing

  setup ctx, do: Factory.setup(ctx)

  test "missing and mismatched local uploads remain pending and do not change usage", ctx do
    missing = blob_fixture(%{company_id: ctx.company.id, author_id: ctx.creator.id, size: 5})
    mismatched = blob_fixture(%{company_id: ctx.company.id, author_id: ctx.creator.id, size: 5}) |> store_blob!("four")
    before_usage = Billing.company_storage_bytes(ctx.company)

    assert {:error, :invalid_upload} = Blobs.finalize_upload(missing)
    assert {:error, :invalid_upload} = Blobs.finalize_upload(mismatched)
    assert Repo.reload(missing).status == :pending
    assert Repo.reload(mismatched).status == :pending
    assert Billing.company_storage_bytes(ctx.company) == before_usage
  end

  test "matching local bytes are counted once, including a zero-byte upload", ctx do
    blob = blob_fixture(%{company_id: ctx.company.id, author_id: ctx.creator.id, size: 5}) |> store_blob!("hello")
    empty = blob_fixture(%{company_id: ctx.company.id, author_id: ctx.creator.id, size: 0}) |> store_blob!("")
    before_usage = Billing.company_storage_bytes(ctx.company)

    assert {:ok, uploaded} = Blobs.finalize_upload(blob)
    assert uploaded.status == :uploaded
    assert uploaded.size == 5
    assert Billing.company_storage_bytes(ctx.company) == before_usage + 5
    assert {:ok, ^uploaded} = Blobs.finalize_upload(uploaded)
    assert {:ok, _} = Blobs.finalize_upload(empty)
    assert Billing.company_storage_bytes(ctx.company) == before_usage + 5
  end

  test "matching bytes can be finalized after the author was deleted", ctx do
    blob = blob_fixture(%{company_id: ctx.company.id, author_id: ctx.creator.id, size: 5}) |> store_blob!("hello")
    blob = blob |> Ecto.Changeset.change(author_id: nil) |> Repo.update!()

    assert {:ok, uploaded} = Blobs.finalize_upload(blob)
    assert uploaded.status == :uploaded
    assert uploaded.author_id == nil
    assert uploaded.size == 5
  end

  test "a negative pending declaration cannot transition to uploaded", ctx do
    blob = blob_fixture(%{company_id: ctx.company.id, author_id: ctx.creator.id})
    blob = blob |> Ecto.Changeset.change(size: -1) |> Repo.update!()
    assert {:error, :invalid_upload} = Blobs.finalize_upload(blob)
    assert Repo.reload(blob).status == :pending
  end

  test "S3 provider failures leave the blob pending", ctx do
    previous_storage_type = Application.get_env(:operately, :storage_type)
    Application.put_env(:operately, :storage_type, "s3")
    on_exit(fn -> Application.put_env(:operately, :storage_type, previous_storage_type) end)
    blob = blob_fixture(%{company_id: ctx.company.id, author_id: ctx.creator.id, size: 5})

    with_mock Operately.Blobs.S3Http, object_size: fn _path -> {:error, :timeout} end do
      assert {:error, {:storage_error, :timeout}} = Blobs.finalize_upload(blob)
    end

    assert Repo.reload(blob).status == :pending
  end
end
