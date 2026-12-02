defmodule OperatelyWeb.Api.Mutations.MarkBlobUploadedTest do
  use OperatelyWeb.TurboCase
  use Oban.Testing, repo: Operately.Repo

  import Operately.BlobsFixtures
  import Operately.PeopleFixtures
  import Mock

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, :mark_blob_uploaded, %{})
    end
  end

  describe "mark_blob_uploaded functionality" do
    setup :register_and_log_in_account

    test "leaves a missing upload pending and does not change usage", ctx do
      blob = blob_fixture(%{company_id: ctx.company.id, author_id: ctx.person.id, size: 5})
      before_usage = Operately.Billing.company_storage_bytes(ctx.company)

      assert {400, _} = mutation(ctx.conn, :mark_blob_uploaded, %{blob_id: blob.id})
      assert Operately.Blobs.get_blob!(blob.id).status == :pending
      assert Operately.Billing.company_storage_bytes(ctx.company) == before_usage
    end

    test "rejects a stored upload whose byte length differs from the declaration", ctx do
      blob = blob_fixture(%{company_id: ctx.company.id, author_id: ctx.person.id, size: 5}) |> store_blob!("four")

      assert {400, _} = mutation(ctx.conn, :mark_blob_uploaded, %{blob_id: blob.id})
      assert Operately.Blobs.get_blob!(blob.id).status == :pending
      assert Operately.Billing.company_storage_bytes(ctx.company) == 0
    end

    test "marks a pending blob as uploaded", ctx do
      blob = blob_fixture(%{company_id: ctx.company.id, author_id: ctx.person.id}) |> store_blob!()

      assert {200, res} = mutation(ctx.conn, :mark_blob_uploaded, %{blob_id: blob.id})

      assert res.blob.id == Paths.blob_id(blob)
      assert res.blob.status == "uploaded"

      blob = Operately.Blobs.get_blob!(blob.id)
      assert blob.status == :uploaded
    end

    test "is idempotent for already uploaded blobs", ctx do
      blob = blob_fixture(%{company_id: ctx.company.id, author_id: ctx.person.id, status: :uploaded})

      assert {200, res} = mutation(ctx.conn, :mark_blob_uploaded, %{blob_id: blob.id})
      assert res.blob.status == "uploaded"

      blob = Operately.Blobs.get_blob!(blob.id)
      assert blob.status == :uploaded
    end

    test "enqueues a near-limit warning email when uploaded storage reaches 90 percent", ctx do
      enable_billing()
      threshold = Operately.Billing.EnforceLimits.near_limit_threshold(Operately.Billing.Plans.storage_limit_bytes(:free))

      blob_fixture(%{
        company_id: ctx.company.id,
        author_id: ctx.person.id,
        status: :uploaded,
        size: threshold - 1
      })

      blob = blob_fixture(%{company_id: ctx.company.id, author_id: ctx.person.id, size: 1}) |> store_blob!()

      Oban.Testing.with_testing_mode(:manual, fn ->
        assert {200, _res} = mutation(ctx.conn, :mark_blob_uploaded, %{blob_id: blob.id})
        assert length(all_enqueued(worker: Operately.Billing.NearLimitAlertEmailWorker)) == 1
        assert {200, _res} = mutation(ctx.conn, :mark_blob_uploaded, %{blob_id: blob.id})
        assert length(all_enqueued(worker: Operately.Billing.NearLimitAlertEmailWorker)) == 1
      end)
    end

    test "returns a controlled server error when storage metadata cannot be read", ctx do
      previous_storage_type = Application.get_env(:operately, :storage_type)
      Application.put_env(:operately, :storage_type, "s3")
      on_exit(fn -> Application.put_env(:operately, :storage_type, previous_storage_type) end)
      blob = blob_fixture(%{company_id: ctx.company.id, author_id: ctx.person.id, size: 5})

      with_mock Operately.Blobs.S3Http, object_size: fn _path -> {:error, :timeout} end do
        assert {500, _} = mutation(ctx.conn, :mark_blob_uploaded, %{blob_id: blob.id})
      end

      assert Operately.Blobs.get_blob!(blob.id).status == :pending
      assert Operately.Billing.company_storage_bytes(ctx.company) == 0
    end

    test "does not allow marking another person's blob", ctx do
      other_person = person_fixture(%{company_id: ctx.company.id})
      blob = blob_fixture(%{company_id: ctx.company.id, author_id: other_person.id})

      assert {403, %{}} = mutation(ctx.conn, :mark_blob_uploaded, %{blob_id: blob.id})

      blob = Operately.Blobs.get_blob!(blob.id)
      assert blob.status == :pending
    end

    test "returns 404 for a missing blob", ctx do
      assert {404, res} = mutation(ctx.conn, :mark_blob_uploaded, %{blob_id: Ecto.UUID.generate()})
      assert res.message == "The requested resource was not found"
    end
  end

  describe "mark_blob_uploaded for import artifacts" do
    setup ctx do
      ctx
      |> Factory.add_account(:account)
      |> Factory.log_in_account(:account)
    end

    test "allows the staging account to mark an import artifact blob as uploaded", ctx do
      blob =
        blob_fixture(%{
          purpose: :company_transfer_import_artifact,
          account_id: ctx.account.id,
          author_id: nil,
          company_id: nil
        }) |> store_blob!()

      assert {200, res} = mutation(ctx.conn, :mark_blob_uploaded, %{blob_id: blob.id})

      assert res.blob.id == Paths.blob_id(blob)
      assert res.blob.status == "uploaded"

      blob = Operately.Blobs.get_blob!(blob.id)
      assert blob.status == :uploaded

      refute_enqueued worker: Operately.Billing.NearLimitAlertEmailWorker
    end
  end

  defp enable_billing do
    Application.put_env(:operately, :billing_enabled, true)
    on_exit(fn -> Application.delete_env(:operately, :billing_enabled) end)
  end
end
