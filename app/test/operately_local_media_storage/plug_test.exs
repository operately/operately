defmodule OperatelyLocalMediaStorage.PlugTest do
  use Operately.DataCase
  import Plug.Test

  alias Operately.Blobs.Tokens
  alias Ecto.Adapters.SQL.Sandbox

  import Mock

  test "pending uploads can be retried, but finalized bytes and usage cannot be replaced" do
    ctx = Factory.setup(%{})
    blob = Operately.BlobsFixtures.blob_fixture(%{company_id: ctx.company.id, author_id: ctx.creator.id, size: 5})
    destination = "/media/#{Operately.Blobs.Blob.path(blob)}"
    on_exit(fn -> File.rm(destination) end)

    assert upload(blob, "first").status == 200
    assert upload(blob, "hello").status == 200
    assert {:ok, _uploaded} = Operately.Blobs.finalize_upload(blob)
    usage = Operately.Billing.company_storage_bytes(ctx.company)
    assert usage == 5

    assert upload(blob, "replacement").status == 409
    assert File.read!(destination) == "hello"
    assert Repo.reload(blob).status == :uploaded
    assert Repo.reload(blob).size == 5
    assert Operately.Billing.company_storage_bytes(ctx.company) == usage
  end

  test "a write racing with finalization cannot replace verified bytes" do
    Sandbox.unboxed_run(Repo, fn ->
      ctx = Factory.setup(%{})
      blob = Operately.BlobsFixtures.blob_fixture(%{company_id: ctx.company.id, author_id: ctx.creator.id, size: 5})
      destination = "/media/#{Operately.Blobs.Blob.path(blob)}"
      parent = self()

      try do
        assert upload(blob, "hello").status == 200

        with_mock File, [:passthrough],
          lstat: fn path ->
            result = :meck.passthrough([path])

            if path == destination do
              send(parent, {:verified, self()})

              receive do
                :continue -> :ok
              after
                5_000 -> raise "finalizer was not released"
              end
            end

            result
          end do
          finalizer = Task.async(fn -> Sandbox.unboxed_run(Repo, fn -> Operately.Blobs.finalize_upload(blob) end) end)
          assert_receive {:verified, pid}, 5_000

          writer =
            Task.async(fn ->
              Sandbox.unboxed_run(Repo, fn ->
                send(parent, :writing)
                upload(blob, "replacement")
              end)
            end)

          try do
            assert_receive :writing, 5_000
            assert Task.yield(writer, 100) == nil
          after
            send(pid, :continue)
          end

          assert {:ok, _} = Task.await(finalizer)
          assert Task.await(writer).status == 409
        end

        assert File.read!(destination) == "hello"
        assert Repo.reload(blob).size == 5
        assert Operately.Billing.company_storage_bytes(ctx.company) == 5
      after
        File.rm(destination)
        Repo.delete!(blob)
        Repo.delete!(ctx.company)
        Repo.delete!(ctx.account)
      end
    end)
  end

  describe "GET requests" do
    test "multipart HTML uploads cannot become inline through metadata or signed URL edits" do
      ctx = Factory.setup(%{})
      html = "<!doctype html><script>window.localUploadMarker = true</script>"
      blob = Operately.BlobsFixtures.blob_fixture(%{company_id: ctx.company.id, author_id: ctx.creator.id, filename: "preview.png", content_type: "image/png", size: byte_size(html)})
      on_exit(fn -> File.rm("/media/#{Operately.Blobs.Blob.path(blob)}") end)
      assert upload(blob, html).status == 200
      {:ok, signed_url} = Operately.Blobs.SignedUrls.Local.get_signed_get_url(blob, "attachment")
      uri = URI.parse(signed_url)
      params = URI.decode_query(uri.query)

      for disposition <- [nil, "attachment", "inline", "invalid"] do
        params = if disposition, do: Map.put(params, "disposition", disposition), else: Map.delete(params, "disposition")
        conn = get_file(Operately.Blobs.Blob.path(blob), params)
        assert_safe_download(conn, html)
      end
    end

    test "active content and incomplete or ambiguous media fall back to inert downloads" do
      unsafe = [
        "<svg xmlns=\"http://www.w3.org/2000/svg\"><script>window.marker=true</script></svg>",
        "<?xml version=\"1.0\"?><html xmlns=\"http://www.w3.org/1999/xhtml\"/>",
        "window.marker = true",
        "%PDF-1.7",
        "",
        <<137, 80, 78, 71, 13, 10, 26, 10>>,
        <<255, 216, 255>>,
        "GIF89a",
        "RIFF" <> <<100::little-32>> <> "WEBPVP8 ",
        <<24::32, "ftypavif", 0::32, "avifmp42", 9::32, "meta", 0, 9::32, "mdat", 0>>,
        <<"GIF89a", 1::little-16, 1::little-16, 0, 0, 0, 59>>,
        <<"RIFF", 22::little-32, "WEBPVP8X", 10::little-32, 0::80>>,
        <<24::32, "ftypisom", 0::32>>,
        <<0x1A, 0x45, 0xDF, 0xA3>>,
        <<0x1A, 0x45, 0xDF, 0xA3, 0x87, 0x42, 0x82, 0x84, "webm">>
      ]

      for bytes <- unsafe do
        path = stored_file(bytes)
        conn = get_file(path, %{"disposition" => "inline", "filename" => "image.png", "content_type" => "image/png"})
        assert_safe_download(conn, bytes)
      end
    end

    test "recognized media uses canonical MIME types and respects download requests" do
      for {extension, mime} <- [{"png", "image/png"}, {"jpg", "image/jpeg"}, {"gif", "image/gif"}, {"webp", "image/webp"}, {"avif", "image/avif"}, {"mp4", "video/mp4"}, {"webm", "video/webm"}] do
        bytes = File.read!("test/fixtures/local_media/preview.#{extension}")
        path = stored_file(bytes)

        for {requested, expected} <- [{nil, "inline"}, {"inline", "inline"}, {"attachment", "attachment"}, {"invalid", "attachment"}] do
          params = if requested, do: %{"disposition" => requested}, else: %{}
          conn = get_file(path, Map.put(params, "filename", "preview"))
          assert conn.status == 200
          assert conn.resp_body == bytes
          assert Plug.Conn.get_resp_header(conn, "content-type") == [mime]
          assert Plug.Conn.get_resp_header(conn, "x-content-type-options") == ["nosniff"]
          assert Plug.Conn.get_resp_header(conn, "content-disposition") == [~s(#{expected}; filename="preview")]
        end

        truncated = binary_part(bytes, 0, byte_size(bytes) - 1)
        assert_safe_download(get_file(stored_file(truncated)), truncated)

        # A recognized prefix alone must not admit a truncated file.
        assert_safe_download(get_file(stored_file(binary_part(bytes, 0, 12))), binary_part(bytes, 0, 12))
      end
    end

    test "server-side nested uploads receive the same policy over the real media HTTP route" do
      ctx = Factory.setup(%{})
      blob = Operately.BlobsFixtures.blob_fixture(%{purpose: :company_transfer_import_artifact, account_id: ctx.account.id})
      html = "<html><script>window.localUploadMarker = true</script></html>"
      source = Path.join(System.tmp_dir!(), Ecto.UUID.generate())

      on_exit(fn ->
        File.rm(source)
        File.rm("/media/#{Operately.Blobs.Blob.path(blob)}")
      end)

      File.write!(source, html)
      assert {:ok, _} = Operately.Blobs.Upload.Local.upload(blob, source)
      {:ok, url} = Operately.Blobs.SignedUrls.Local.get_signed_get_url(blob, "inline")

      assert {:ok, response} = Req.get(url, retry: false, decode_body: false)
      assert response.status == 200
      assert response.body == html
      assert response.headers["content-type"] == ["application/octet-stream"]
      assert response.headers["x-content-type-options"] == ["nosniff"]
      assert ["attachment;" <> _] = response.headers["content-disposition"]
      assert response.headers["cache-control"] == ["public, max-age=31536000, immutable"]
    end

    test "filenames are encoded without allowing response header injection" do
      filename = "résumé \"\\\r\n.html"
      conn = get_file(stored_file("hello"), %{"filename" => filename, "disposition" => "inline"})
      encoded = URI.encode(filename, &URI.char_unreserved?/1)
      assert Plug.Conn.get_resp_header(conn, "content-disposition") == [~s(attachment; filename="#{encoded}"; filename*=utf-8''#{encoded})]
    end

    test "returns 404 for a missing file without file cache or disposition headers" do
      path = "missing-#{Ecto.UUID.generate()}/image.png"
      token = Tokens.gen_get_token(path)

      conn =
        conn(:get, "/#{path}?token=#{token}")
        |> Plug.Conn.fetch_query_params()
        |> OperatelyLocalMediaStorage.Plug.call(OperatelyLocalMediaStorage.Plug.init([]))

      assert conn.status == 404
      assert conn.state == :sent
      assert Plug.Conn.get_resp_header(conn, "cache-control") != ["public, max-age=31536000, immutable"]
      assert Plug.Conn.get_resp_header(conn, "content-disposition") == []
    end

    test "serves an existing file with cache and disposition headers" do
      path = "local-media-download-#{Ecto.UUID.generate()}.txt"
      destination = "/media/#{path}"
      token = Tokens.gen_get_token(path)

      File.mkdir_p!("/media")
      on_exit(fn -> File.rm(destination) end)
      File.write!(destination, "hello")

      conn =
        conn(:get, "/#{path}?token=#{token}&disposition=attachment&filename=example.txt")
        |> Plug.Conn.fetch_query_params()
        |> OperatelyLocalMediaStorage.Plug.call(OperatelyLocalMediaStorage.Plug.init([]))

      assert conn.status == 200
      assert conn.resp_body == "hello"
      assert Plug.Conn.get_resp_header(conn, "cache-control") == ["public, max-age=31536000, immutable"]
      assert Plug.Conn.get_resp_header(conn, "content-disposition") == [~s(attachment; filename="example.txt")]
    end

    test "rejects an invalid token even when the file is missing" do
      path = "missing-#{Ecto.UUID.generate()}.png"

      conn =
        conn(:get, "/#{path}?token=invalid")
        |> Plug.Conn.fetch_query_params()
        |> OperatelyLocalMediaStorage.Plug.call(OperatelyLocalMediaStorage.Plug.init([]))

      assert conn.status == 401
      assert conn.halted
    end
  end

  describe "cache headers functionality" do
    test "put_cache_headers/1 adds correct cache control header" do
      # Test the cache headers function directly
      conn =
        conn(:get, "/test-file.txt")
        |> OperatelyLocalMediaStorage.Plug.put_cache_headers()

      assert [cache_control] = Plug.Conn.get_resp_header(conn, "cache-control")
      # Update this assertion based on what you actually set in the plug
      assert String.contains?(cache_control, "max-age=31536000")
      assert String.contains?(cache_control, "immutable")
    end

    test "token generation works for cache-friendly URLs" do
      # Test that tokens are consistent (cache-friendly)
      path = "test-file.jpg"

      token1 = Tokens.gen_get_token(path)
      # Small delay
      Process.sleep(100)
      token2 = Tokens.gen_get_token(path)

      # Tokens should be identical within the same time window
      assert token1 == token2
    end
  end

  describe "OPTIONS request handling" do
    test "OPTIONS requests bypass token verification" do
      conn = conn(:options, "/test-path")
      result = OperatelyLocalMediaStorage.Plug.verify_token(conn, nil)

      assert result == conn
    end

    test "OPTIONS requests with missing path params do not crash" do
      conn = conn(:options, "/test-path")
      conn = %{conn | params: %{}}

      result = OperatelyLocalMediaStorage.Plug.verify_token(conn, nil)

      assert result == conn
    end

    test "OPTIONS requests with no token do not crash" do
      conn = conn(:options, "/test-path")
      conn = %{conn | query_params: %{}, body_params: %{}}

      result = OperatelyLocalMediaStorage.Plug.verify_token(conn, nil)

      assert result == conn
    end

    test "OPTIONS requests return 401 through full plug pipeline" do
      conn =
        conn(:options, "/test-path")
        |> OperatelyLocalMediaStorage.Plug.call(OperatelyLocalMediaStorage.Plug.init([]))

      assert conn.status == 401
      assert conn.resp_body == "Unauthorized"
    end
  end

  describe "nested paths" do
    test "verify_token/2 accepts upload tokens for nested paths" do
      path = "company-transfer-import-artifacts/account/blob"
      token = Tokens.gen_upload_token(path)

      conn =
        conn(:put, "/#{path}?token=#{token}")
        |> Plug.Conn.fetch_query_params()

      conn = %{conn | params: %{"path" => String.split(path, "/")}, body_params: %{}}

      result = OperatelyLocalMediaStorage.Plug.verify_token(conn, nil)

      assert result == conn
    end

    test "PUT requests upload files to nested paths" do
      ctx = Factory.setup(%{})
      blob = Operately.BlobsFixtures.blob_fixture(%{purpose: :company_transfer_import_artifact, account_id: ctx.account.id})

      destination = "/media/#{Operately.Blobs.Blob.path(blob)}"
      on_exit(fn -> File.rm(destination) end)

      assert upload(blob, "hello").status == 200
      assert File.read!(destination) == "hello"
    end
  end

  defp stored_file(bytes) do
    path = "local-media-#{Ecto.UUID.generate()}"
    File.mkdir_p!("/media")
    File.write!("/media/#{path}", bytes)
    on_exit(fn -> File.rm("/media/#{path}") end)
    path
  end

  defp get_file(path, params \\ %{}) do
    query = params |> Map.put_new("token", Tokens.gen_get_token(path)) |> URI.encode_query()

    conn(:get, "/#{path}?#{query}")
    |> Plug.Conn.fetch_query_params()
    |> OperatelyLocalMediaStorage.Plug.call(OperatelyLocalMediaStorage.Plug.init([]))
  end

  defp assert_safe_download(conn, bytes) do
    assert conn.status == 200
    assert conn.resp_body == bytes
    assert Plug.Conn.get_resp_header(conn, "content-type") == ["application/octet-stream"]
    assert Plug.Conn.get_resp_header(conn, "x-content-type-options") == ["nosniff"]
    assert ["attachment;" <> _] = Plug.Conn.get_resp_header(conn, "content-disposition")
  end

  defp upload(blob, contents) do
    source = Path.join(System.tmp_dir!(), "local-media-upload-#{Ecto.UUID.generate()}")
    path = Operately.Blobs.Blob.path(blob)
    token = Tokens.gen_upload_token(path)
    File.write!(source, contents)

    try do
      conn = conn(:put, "/#{path}?token=#{token}") |> Plug.Conn.fetch_query_params()
      conn = %{conn | body_params: %{"file" => %{path: source}}}
      OperatelyLocalMediaStorage.Plug.call(conn, OperatelyLocalMediaStorage.Plug.init([]))
    after
      File.rm(source)
    end
  end
end
