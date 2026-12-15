defmodule OperatelyWeb.Api.Mutations.CreateBlobTest do
  use OperatelyWeb.TurboCase
  use Oban.Testing, repo: Operately.Repo

  import Operately.BlobsFixtures

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, :create_blob, %{})
    end
  end

  describe "create_blob functionality" do
    setup :register_and_log_in_account

    test "it returns no blobs when files are omitted", ctx do
      initial_blob_count = Repo.aggregate(Operately.Blobs.Blob, :count, :id)

      assert {200, %{blobs: []}} = mutation(ctx.conn, :create_blob, %{})
      assert Repo.aggregate(Operately.Blobs.Blob, :count, :id) == initial_blob_count
    end

    test "it creates a new blob record in the database", ctx do
      assert {200, res} =
               mutation(ctx.conn, :create_blob, %{
                 files: [
                   %{filename: "test.txt", size: 1024, content_type: "text/plain"}
                 ]
               })

      blob = hd(res.blobs)

      assert blob.id != nil
      assert blob.url == "/blobs/#{blob.id}"
      assert blob.signed_upload_url != nil

      blob = Operately.Blobs.get_blob!(blob.id)
      assert blob.storage_type != nil
      assert blob.attachment_state == :fresh
      assert blob.purpose == :company_file
      assert blob.account_id == nil
    end

    test "it does not enqueue a limit email for pending blobs", ctx do
      enable_billing()

      Oban.Testing.with_testing_mode(:manual, fn ->
        assert {200, _res} =
                 mutation(ctx.conn, :create_blob, %{
                   files: [
                     %{filename: "test.txt", size: 1024, content_type: "text/plain"}
                   ]
                 })

        refute_enqueued worker: Operately.Billing.LimitBreachAlertEmailWorker
        refute_enqueued worker: Operately.Billing.NearLimitAlertEmailWorker
      end)
    end

    test "it creates multiple blob records in the database", ctx do
      assert {200, res} =
               mutation(ctx.conn, :create_blob, %{
                 files: [
                   %{filename: "test.txt", size: 1024, content_type: "text/plain"},
                   %{filename: "test.txt", size: 1024, content_type: "image/jpeg", width: 1920, height: 1080},
                   %{filename: "test.txt", size: 1024, content_type: "image/jpeg"}
                 ]
               })

      assert length(res.blobs) == 3

      Enum.each(res.blobs, fn blob ->
        assert blob.id != nil
        assert blob.url == "/blobs/#{blob.id}"
        assert blob.signed_upload_url != nil

        blob = Operately.Blobs.get_blob!(blob.id)
        assert blob.storage_type != nil
        assert blob.purpose == :company_file
        assert blob.account_id == nil
      end)
    end

    test "it blocks uploads that would exceed the storage limit", ctx do
      enable_billing()

      blob_fixture(%{
        company_id: ctx.company.id,
        author_id: ctx.person.id,
        status: :uploaded,
        size: Operately.Billing.Plans.storage_limit_bytes(:free)
      })

      initial_blob_count = Repo.aggregate(Operately.Blobs.Blob, :count, :id)

      assert {400, res} =
               mutation(ctx.conn, :create_blob, %{
                 files: [
                   %{filename: "test.txt", size: 1, content_type: "text/plain"}
                 ]
               })

      assert res.message ==
               "This company has reached its storage limit: 1 GB of 1 GB used. Uploading files is blocked until this company is back within its plan limits."
      assert res.details.code == "storage_limit_exceeded"
      assert res.details.limit_key == "storage_bytes"
      assert res.details.current_usage == Operately.Billing.Plans.storage_limit_bytes(:free)
      assert Repo.aggregate(Operately.Blobs.Blob, :count, :id) == initial_blob_count
    end

    test "it does not block uploads when billing is disabled", ctx do
      Application.put_env(:operately, :billing_enabled, false)
      on_exit(fn -> Application.delete_env(:operately, :billing_enabled) end)

      blob_fixture(%{
        company_id: ctx.company.id,
        author_id: ctx.person.id,
        status: :uploaded,
        size: Operately.Billing.Plans.storage_limit_bytes(:free)
      })

      assert {200, res} =
               mutation(ctx.conn, :create_blob, %{
                 files: [
                   %{filename: "test.txt", size: 1, content_type: "text/plain"}
                 ]
               })

      assert length(res.blobs) == 1
    end

    test "it rejects files with invalid sizes instead of treating them as zero", ctx do
      initial_blob_count = Repo.aggregate(Operately.Blobs.Blob, :count, :id)

      assert {400, res} =
               mutation(ctx.conn, :create_blob, %{
                 files: [
                   %{filename: "test.txt", size: nil, content_type: "text/plain"}
                 ]
               })

      assert res.message == "File size must be a non-negative integer"
      assert Repo.aggregate(Operately.Blobs.Blob, :count, :id) == initial_blob_count
    end
  end

  describe "external create_blob with no files" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.add_api_token(:write_token, :creator, read_only: false)
    end

    for {name, inputs} <- [{"omitted", %{}}, {"null", %{files: nil}}, {"empty", %{files: []}}] do
      test "returns no blobs for #{name} files", ctx do
        initial_blob_count = Repo.aggregate(Operately.Blobs.Blob, :count, :id)

        assert {200, %{blobs: []}} = external_mutation(ctx.conn, ctx.write_token, :create_blob, unquote(Macro.escape(inputs)))
        assert Repo.aggregate(Operately.Blobs.Blob, :count, :id) == initial_blob_count
      end
    end
  end

  defp enable_billing do
    Application.put_env(:operately, :billing_enabled, true)
    on_exit(fn -> Application.delete_env(:operately, :billing_enabled) end)
  end
end
