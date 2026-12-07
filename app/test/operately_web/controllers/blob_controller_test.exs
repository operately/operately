defmodule OperatelyWeb.BlobControllerTest do
  use OperatelyWeb.ConnCase

  alias Operately.Blobs.Blob
  alias Operately.BlobsFixtures
  alias Operately.Support.Factory

  setup ctx do
    Factory.setup(ctx)
  end

  test "a member can download a colleague's file without a company header", ctx do
    ctx = Factory.add_company_member(ctx, :colleague)
    file = uploaded_file(ctx.colleague)

    conn = ctx.conn |> log_in_account(ctx.account) |> delete_req_header("x-company-id") |> get(Blob.url(file))

    assert conn.status == 302
    assert [url] = get_resp_header(conn, "location")
    assert URI.parse(url).path =~ Blob.path(file)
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
    file = uploaded_file(other.creator)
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
    file = uploaded_file(ctx.creator)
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

  test "a support session grants its admin access only to the supported company's files", ctx do
    ctx = Factory.add_account(ctx, :admin)
    {:ok, admin} = Operately.People.Account.promote_to_admin(ctx.admin)
    {:ok, token} = OperatelyEE.SupportSession.create_support_session_token(admin, ctx.company)
    conn = log_in_account(ctx.conn, admin)
    file = uploaded_file(ctx.creator)

    assert get(conn, Blob.url(file)).status == 404
    support_conn = put_req_cookie(conn, "support_session_token", token)
    assert get(support_conn, Blob.url(file)).status == 302

    other = Factory.setup(%{})
    assert get(support_conn, Blob.url(uploaded_file(other.creator))).status == 404
    artifact = BlobsFixtures.blob_fixture(%{purpose: :company_transfer_import_artifact, account_id: ctx.account.id, status: :uploaded})
    assert get(support_conn, Blob.url(artifact)).status == 404

    {:ok, other_admin} = Operately.People.Account.promote_to_admin(other.account)
    wrong_account = ctx.conn |> log_in_account(other_admin) |> put_req_cookie("support_session_token", token)
    assert get(wrong_account, Blob.url(file)).status == 404

    Factory.suspend_company_member(ctx, :creator)
    assert get(support_conn, Blob.url(file)).status == 404
  end

  defp uploaded_file(author) do
    BlobsFixtures.blob_fixture(%{company_id: author.company_id, author_id: author.id, status: :uploaded})
  end
end
