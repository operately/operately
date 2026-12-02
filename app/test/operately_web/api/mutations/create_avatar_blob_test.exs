defmodule OperatelyWeb.Api.Mutations.CreateAvatarBlobTest do
  use OperatelyWeb.TurboCase

  import Operately.BlobsFixtures

  @max_size 12 * 1024 * 1024

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, :create_avatar_blob, %{})
    end
  end

  describe "create_avatar_blob functionality" do
    setup :register_and_log_in_account

    test "rejects a negative avatar without inserting a blob or reducing storage usage", ctx do
      before_count = Repo.aggregate(Operately.Blobs.Blob, :count)
      before_usage = Operately.Billing.company_storage_bytes(ctx.company)

      assert {400, _} = mutation(ctx.conn, :create_avatar_blob, %{files: [%{filename: "avatar.png", size: -1_048_576, content_type: "image/png"}]})

      assert Repo.aggregate(Operately.Blobs.Blob, :count) == before_count
      assert Operately.Billing.company_storage_bytes(ctx.company) == before_usage
    end

    test "rejects an invalid batch atomically", ctx do
      before_count = Repo.aggregate(Operately.Blobs.Blob, :count)
      files = [
        %{filename: "valid.png", size: 1, content_type: "image/png"},
        %{filename: "invalid.png", size: -1, content_type: "image/png"}
      ]

      assert {400, _} = mutation(ctx.conn, :create_avatar_blob, %{files: files})
      assert Repo.aggregate(Operately.Blobs.Blob, :count) == before_count
    end

    test "creates a blob record when size is within limit", ctx do
      assert {200, res} =
               mutation(ctx.conn, :create_avatar_blob, %{
                 files: [
                   %{
                     filename: "avatar.png",
                     size: @max_size - 1,
                     content_type: "image/png"
                   }
                 ]
               })

      assert length(res.blobs) == 1

      blob_id = hd(res.blobs).id
      assert blob_id
      assert Operately.Blobs.get_blob!(blob_id)
    end

    test "returns an error when size exceeds limit", ctx do
      assert {400, resp} =
               mutation(ctx.conn, :create_avatar_blob, %{
                 files: [
                   %{
                     filename: "huge-avatar.png",
                     size: @max_size + 1,
                     content_type: "image/png"
                   }
                 ]
               })

      assert resp.message == "Avatar file is too large"
    end

    test "accepts the avatar size boundary", ctx do
      assert {200, %{blobs: [blob]}} = mutation(ctx.conn, :create_avatar_blob, %{files: [%{filename: "avatar.png", size: @max_size, content_type: "image/png"}]})
      assert Operately.Blobs.get_blob!(blob.id).size == @max_size
    end

    test "a stored avatar finalizes and adds its verified byte length", ctx do
      before_usage = Operately.Billing.company_storage_bytes(ctx.company)
      assert {200, %{blobs: [created]}} = mutation(ctx.conn, :create_avatar_blob, %{files: [%{filename: "avatar.png", size: 5, content_type: "image/png"}]})
      blob = Operately.Blobs.get_blob!(created.id) |> store_blob!("hello")

      assert {200, _} = mutation(ctx.conn, :mark_blob_uploaded, %{blob_id: blob.id})
      assert Operately.Billing.company_storage_bytes(ctx.company) == before_usage + 5
    end

    test "checks the company quota for the whole avatar batch", ctx do
      Application.put_env(:operately, :billing_enabled, true)
      on_exit(fn -> Application.delete_env(:operately, :billing_enabled) end)

      blob_fixture(%{company_id: ctx.company.id, author_id: ctx.person.id, status: :uploaded, size: Operately.Billing.Plans.storage_limit_bytes(:free) - 1})
      before_count = Repo.aggregate(Operately.Blobs.Blob, :count)
      files = [
        %{filename: "one.png", size: 1, content_type: "image/png"},
        %{filename: "two.png", size: 1, content_type: "image/png"}
      ]

      assert {400, _} = mutation(ctx.conn, :create_avatar_blob, %{files: files})
      assert Repo.aggregate(Operately.Blobs.Blob, :count) == before_count
    end
  end
end
