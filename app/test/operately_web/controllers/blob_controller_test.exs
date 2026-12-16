defmodule OperatelyWeb.BlobControllerTest do
  use OperatelyWeb.ConnCase

  alias Operately.Access.Binding
  alias Operately.Blobs.Blob
  alias Operately.BlobsFixtures
  alias Operately.Repo
  alias Operately.Support.Factory

  setup ctx do
    Factory.setup(ctx)
  end

  test "an anonymous request gets an empty 404 without a redirect", ctx do
    conn = get(ctx.conn, Blob.url(uploaded_file(ctx.creator)))

    assert response(conn, 404) == ""
    assert get_resp_header(conn, "location") == []
  end

  test "a member can download a colleague's avatar without a company header", ctx do
    ctx = Factory.add_company_member(ctx, :colleague)
    file = avatar(ctx.colleague)

    conn = ctx.conn |> log_in_account(ctx.account) |> delete_req_header("x-company-id") |> get(Blob.url(file))

    assert conn.status == 302
    assert [url] = get_resp_header(conn, "location")
    assert URI.parse(url).path =~ Blob.path(file)
  end

  test "a file and its S3 preview both require current access to their space", ctx do
    configure_s3()

    ctx =
      ctx
      |> Factory.add_space(:private, company_permissions: Binding.no_access())
      |> Factory.add_space_member(:reader, :private, permissions: :view_access)
      |> Factory.add_resource_hub(:hub, :private, :creator)
      |> Factory.add_file(:file, :hub)
      |> Factory.preload(:reader, :account)

    file = Repo.get!(Blob, ctx.file.blob_id) |> Ecto.Changeset.change(status: :uploaded, attachment_state: :claimed) |> Repo.update!()
    preview = uploaded_file(ctx.creator) |> Ecto.Changeset.change(storage_type: :s3, attachment_state: :claimed) |> Repo.update!()
    ctx.file |> Ecto.Changeset.change(preview_blob_id: preview.id) |> Repo.update!()
    conn = ctx.conn |> log_in_account(ctx.reader.account) |> delete_req_header("x-company-id")

    assert [local] = get(conn, Blob.url(file)) |> get_resp_header("location")
    assert URI.parse(local).path == "/media/" <> Blob.path(file)
    assert [s3] = get(conn, Blob.url(preview)) |> get_resp_header("location")
    assert URI.parse(s3).query =~ "X-Amz-Signature"

    assert {:ok, _} = Operately.Operations.GroupMemberRemoving.run(ctx.creator, ctx.private, ctx.reader.id)

    for blob <- [file, preview] do
      denied = get(conn, Blob.url(blob))
      assert response(denied, 404) == ""
      assert get_resp_header(denied, "location") == []
    end
  end

  test "an attachment redirect uses the requested filename", ctx do
    file = uploaded_file(ctx.creator)
    filename = "Renamed vidéo \"final\".mp4"
    query = URI.encode_query(%{"disposition" => "attachment", "filename" => filename})

    conn = ctx.conn |> log_in_account(ctx.account) |> get("#{Blob.url(file)}?#{query}")

    assert conn.status == 302
    assert [url] = get_resp_header(conn, "location")
    params = URI.parse(url).query |> URI.decode_query()
    assert params["disposition"] == "attachment"
    assert params["filename"] == filename
  end

  test "an empty attachment filename falls back to the uploaded filename", ctx do
    file = uploaded_file(ctx.creator)
    conn = ctx.conn |> log_in_account(ctx.account) |> get("#{Blob.url(file)}?disposition=attachment&filename=")

    assert [url] = get_resp_header(conn, "location")
    params = URI.parse(url).query |> URI.decode_query()
    assert params["filename"] == file.filename
  end

  test "inline redirects ignore an optional attachment filename", ctx do
    file = uploaded_file(ctx.creator)
    conn = ctx.conn |> log_in_account(ctx.account) |> get("#{Blob.url(file)}?filename=renamed.mp4")

    assert conn.status == 302
    assert [url] = get_resp_header(conn, "location")
    params = URI.parse(url).query |> URI.decode_query()
    assert params["disposition"] == "inline"
    assert params["filename"] == file.filename
  end

  test "membership in another company does not grant access", ctx do
    other = Factory.setup(%{})
    file = avatar(other.creator)
    conn = ctx.conn |> log_in_account(ctx.account) |> get(Blob.url(file))

    assert conn.status == 404
    assert get_resp_header(conn, "location") == []
  end

  test "a suspended membership cannot download a company file", ctx do
    file = uploaded_file(ctx.creator)
    Factory.suspend_company_member(ctx, :creator)
    conn = ctx.conn |> log_in_account(ctx.account) |> delete_req_header("x-company-id") |> get(Blob.url(file))

    assert conn.status == 404
    assert get_resp_header(conn, "location") == []
  end

  test "removal rejects a private download through the original browser session", ctx do
    ctx = ctx |> Factory.add_company_member(:member) |> Factory.preload(:member, :account) |> Factory.log_in_person(:member)
    ctx.member.account |> Ecto.Changeset.change(first_login_at: DateTime.utc_now() |> DateTime.truncate(:second)) |> Operately.Repo.update!()
    file = avatar(ctx.creator)
    conn = delete_req_header(ctx.conn, "x-company-id")
    assert get(conn, Blob.url(file)).status == 302
    assert {:ok, _} = Operately.Operations.CompanyMemberRemoving.run(ctx.creator, Operately.Repo.reload(ctx.member))
    response = get(conn, Blob.url(file))
    assert response.status == 404
    assert get_resp_header(response, "location") == []
  end

  test "only the owning account can download an import artifact, including before joining a company", ctx do
    ctx = Factory.add_account(ctx, :importer)
    artifact = BlobsFixtures.blob_fixture(%{purpose: :company_transfer_import_artifact, account_id: ctx.importer.id, status: :uploaded})

    owner = ctx.conn |> log_in_account(ctx.importer) |> get(Blob.url(artifact))
    assert owner.status == 302
    assert [url] = get_resp_header(owner, "location")
    assert URI.parse(url).path =~ Blob.path(artifact)

    other = ctx.conn |> log_in_account(ctx.account) |> get(Blob.url(artifact))
    assert other.status == 404
    assert get_resp_header(other, "location") == []
  end

  test "a support session does not grant access to company files", ctx do
    ctx = Factory.add_account(ctx, :admin)
    {:ok, admin} = Operately.People.Account.promote_to_admin(ctx.admin)
    {:ok, token} = OperatelyEE.SupportSession.create_support_session_token(admin, ctx.company)
    conn = ctx.conn |> log_in_account(admin) |> put_req_cookie("support_session_token", token)

    denied = get(conn, Blob.url(avatar(ctx.creator)))
    assert response(denied, 404) == ""
    assert get_resp_header(denied, "location") == []
  end

  defp avatar(person) do
    blob = uploaded_file(person)
    {:ok, _} = Operately.Operations.PersonPictureUpdating.run(person, person, %{avatar_blob_id: blob.id, avatar_url: Blob.url(blob)})
    blob
  end

  defp uploaded_file(author) do
    BlobsFixtures.blob_fixture(%{company_id: author.company_id, author_id: author.id})
    |> Ecto.Changeset.change(status: :uploaded)
    |> Repo.update!()
  end

  defp configure_s3 do
    env = %{
      "OPERATELY_STORAGE_S3_BUCKET" => "test-bucket",
      "OPERATELY_STORAGE_S3_REGION" => "us-east-1",
      "OPERATELY_STORAGE_S3_ACCESS_KEY_ID" => "test-key",
      "OPERATELY_STORAGE_S3_SECRET_ACCESS_KEY" => "test-secret"
    }

    original = Map.take(System.get_env(), Map.keys(env))
    System.put_env(env)

    on_exit(fn ->
      Enum.each(Map.keys(env), &System.delete_env/1)
      System.put_env(original)
    end)
  end
end
