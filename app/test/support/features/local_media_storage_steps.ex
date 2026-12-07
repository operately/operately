defmodule Operately.Support.Features.LocalMediaStorageSteps do
  use Operately.FeatureCase

  alias Operately.Blobs.{Blob, SignedUrls}
  alias Wallaby.Browser

  step :setup_upload, ctx do
    ctx = ctx |> Factory.setup() |> Factory.add_company_member(:recipient)
    marker = "local-upload-#{Ecto.UUID.generate()}"
    html = "<!doctype html><script>localStorage.setItem('#{marker}', 'executed')</script>"

    html_blob = create_blob(ctx, html, "preview.png")
    download_dir = Path.join(System.tmp_dir!(), marker)
    File.mkdir_p!(download_dir)
    on_exit(fn -> File.rm_rf!(download_dir) end)

    Map.merge(ctx, %{marker: marker, html: html, html_blob: html_blob, download_dir: download_dir})
  end

  step :upload_as_creator, ctx do
    ctx = Factory.log_in_person(ctx, :creator)
    upload(ctx.session, ctx.html_blob, ctx.html)
    ctx
  end

  step :sign_in_as_recipient, ctx do
    ctx
    |> start_download_session()
    |> Factory.log_in_person(:recipient)
    |> UI.assert_has(testid: "company-home")
  end

  def start_download_session(ctx) do
    # Separate browser profile with an isolated download directory and session cookie.
    capabilities = Wallaby.Chrome.default_capabilities()

    capabilities =
      put_in(capabilities, [:chromeOptions, :prefs], %{
        "download.default_directory" => ctx.download_dir,
        "download.prompt_for_download" => false,
        "profile.default_content_setting_values.automatic_downloads" => 1
      })

    metadata = Phoenix.Ecto.SQL.Sandbox.metadata_for(Repo, self())
    {:ok, session} = Wallaby.start_session(metadata: metadata, capabilities: capabilities)
    on_exit(fn -> Wallaby.end_session(session) end)

    Map.put(ctx, :session, session)
  end

  step :assert_html_downloads_without_execution, ctx do
    {:ok, url} = SignedUrls.Local.get_signed_get_url(ctx.html_blob, "inline")
    Browser.execute_script(ctx.session, "window.location.href = #{Jason.encode!(url)}")

    download = Path.join(ctx.download_dir, ctx.html_blob.filename)

    attempts(ctx, 50, fn ->
      assert File.read(download) == {:ok, ctx.html}
    end)

    Browser.execute_script(ctx.session, "return localStorage.getItem(#{Jason.encode!(ctx.marker)})", fn marker ->
      assert is_nil(marker)
    end)

    UI.assert_has(ctx, testid: "company-home")
  end

  defp create_blob(ctx, bytes, filename) do
    blob = Operately.BlobsFixtures.blob_fixture(%{company_id: ctx.company.id, author_id: ctx.creator.id, filename: filename, content_type: "image/png", size: byte_size(bytes)})
    on_exit(fn -> File.rm("/media/#{Blob.path(blob)}") end)
    blob
  end

  defp upload(session, blob, bytes) do
    {:ok, url} = SignedUrls.Local.get_signed_upload_url(blob)

    Browser.execute_script(
      session,
      """
      const bytes = Uint8Array.from(atob(#{Jason.encode!(Base.encode64(bytes))}), c => c.charCodeAt(0));
      const form = new FormData();
      form.append('file', new File([bytes], 'preview.png', {type: 'image/png'}));
      const request = new XMLHttpRequest();
      request.open('PUT', #{Jason.encode!(url)}, false);
      request.send(form);
      return request.status;
      """,
      fn status -> assert status == 200 end
    )
  end
end
