defmodule Operately.Support.Features.ResourceHubFileSteps do
  use Operately.FeatureCase

  alias Operately.ResourceHubs.ResourceHub
  alias Operately.ResourceHubs.File, as: HubFile
  alias Operately.Support.Features.LocalMediaStorageSteps
  alias Operately.Support.Features.NotificationsSteps
  alias Operately.Support.Features.EmailSteps
  alias Operately.Support.Features.ResourceHubSteps, as: Steps

  def setup(ctx), do: Steps.setup(ctx)
  def visit_resource_hub_page(ctx), do: Steps.visit_resource_hub_page(ctx)
  def navigate_back(ctx, link), do: Steps.navigate_back(ctx, link)
  def assert_navigation_links(ctx, links), do: Steps.assert_navigation_links(ctx, links)
  def refute_navigation_links(ctx, links), do: Steps.refute_navigation_links(ctx, links)

  step :given_nested_folders_exist, ctx do
    ctx
    |> Steps.create_nested_folders()
  end

  step :given_file_within_nested_folders_exists, ctx do
    ctx = Steps.create_nested_folders(ctx)

    file = create_file(ctx, ctx.hub, ctx.five.id)
    Map.put(ctx, :file, file)
  end

  step :given_file_within_folder_exists, ctx do
    ctx =
      ctx
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_folder(:folder, :hub)

    file = create_file(ctx, ctx.hub, ctx.folder.id)
    Map.put(ctx, :file, file)
  end

  step :given_file_exists, ctx, hub_key \\ nil do
    file =
      if hub_key do
        create_file(ctx, ctx[hub_key])
      else
        {:ok, hub} = ResourceHub.get(:system, space_id: ctx.space.id)

        create_file(ctx, hub)
      end

    Map.put(ctx, :file, file)
  end

  step :given_video_file_exists, ctx do
    {:ok, hub} = ResourceHub.get(:system, space_id: ctx.space.id)
    bytes = File.read!("test/fixtures/local_media/preview.mp4")

    file = create_file(ctx, hub, nil,
      blob_attrs: %{filename: "uploaded-video.mp4", content_type: "video/mp4", size: byte_size(bytes)},
      contents: bytes,
      preview_blob_id: store_video_preview(ctx).id
    )

    download_dir = Path.join(System.tmp_dir!(), "file-download-#{Ecto.UUID.generate()}")
    File.mkdir_p!(download_dir)
    on_exit(fn -> File.rm_rf!(download_dir) end)

    Map.merge(ctx, %{file: file, hub: hub, video_bytes: bytes, download_dir: download_dir})
    |> LocalMediaStorageSteps.start_download_session()
  end

  step :visit_files_on_second_origin, ctx do
    {:ok, hub} = ResourceHub.get(:system, space_id: ctx.space.id)
    origin = "http://127.0.0.1:4002"
    assert URI.parse(OperatelyWeb.Endpoint.url()).host != "127.0.0.1"
    login_url = "#{origin}/accounts/auth/test_login?" <> URI.encode_query(%{id: ctx.creator.account_id})

    ctx
    |> UI.visit(login_url)
    |> UI.assert_has(testid: "company-home")
    |> UI.visit(origin <> Paths.resource_hub_path(ctx.company, hub))
  end

  step :download_renamed_video_from_list, ctx do
    file_id = Steps.get_resource_id("Renamed video.mp4", :file)

    ctx
    |> UI.click(testid: UI.testid(["menu", file_id]))
    |> UI.click(testid: UI.testid(["download", file_id]))
  end

  step :visit_renamed_file_page, ctx do
    {:ok, file} = HubFile.get(:system, name: "Renamed video.mp4")
    UI.visit(ctx, "http://127.0.0.1:4002" <> Paths.file_path(ctx.company, file))
  end

  step :download_renamed_video_from_detail, ctx do
    File.rm(Path.join(ctx.download_dir, "Renamed video.mp4"))

    ctx
    |> UI.click(testid: "options-button")
    |> UI.click(testid: "download-file-link")
  end

  step :given_video_file_in_folder, ctx do
    ctx = Factory.add_folder(ctx, :folder, :hub)

    create_file(ctx, ctx.hub, ctx.folder.id,
      name: "Folder video.mp4",
      blob_attrs: %{filename: "uploaded-video.mp4", content_type: "video/mp4", size: byte_size(ctx.video_bytes)},
      contents: ctx.video_bytes,
      preview_blob_id: store_video_preview(ctx).id
    )

    ctx
  end

  step :visit_folder_on_second_origin, ctx do
    UI.visit(ctx, "http://127.0.0.1:4002" <> Paths.folder_path(ctx.company, ctx.folder))
  end

  step :download_video_from_folder_list, ctx do
    file_id = Steps.get_resource_id("Folder video.mp4", :file)

    ctx
    |> UI.click(testid: UI.testid(["menu", file_id]))
    |> UI.click(testid: UI.testid(["download", file_id]))
  end

  step :assert_video_downloaded, ctx, opts do
    download = Path.join(ctx.download_dir, Keyword.fetch!(opts, :filename))

    attempts(ctx, 50, fn ->
      assert File.read(download) == {:ok, ctx.video_bytes}
    end)

    ctx
    |> UI.assert_has(testid: Keyword.fetch!(opts, :page_test_id))
  end

  step :visit_file_page, ctx do
    UI.visit(ctx, Paths.file_path(ctx.company, ctx.file))
  end

  step :edit_file, ctx, attrs do
    ctx
    |> UI.click(testid: "edit-file-link")
    |> UI.refute_has(testid: "edit-file-link")
    |> UI.fill(testid: "title", with: attrs.title)
    |> UI.fill_rich_text(attrs.description)
    |> UI.click(testid: "submit")
    |> UI.refute_has(testid: "submit")
  end

  step :edit_file_from_files_list, ctx, attrs do
    file_id = Steps.get_resource_id(attrs.original_title, :file)
    menu_id = UI.testid(["menu", file_id])
    edit_id = UI.testid(["edit", file_id])

    ctx
    |> UI.click(testid: menu_id)
    |> UI.click(testid: edit_id)
    |> UI.refute_has(testid: edit_id)
    |> UI.fill(testid: "title", with: attrs.title)
    |> UI.fill_rich_text(attrs.description)
    |> UI.click(testid: "submit")
    |> UI.refute_has(testid: "submit")
  end

  step :assert_file_content, ctx, attrs do
    {:ok, file} = HubFile.get(:system, name: attrs.title)

    ctx
    |> UI.assert_page(Paths.file_path(ctx.company, file))
    |> UI.assert_text(attrs.title)
    |> UI.assert_text(attrs.description)
  end

  #
  # Feed
  #

  step :assert_file_commented_on_company_feed, ctx do
    ctx
    |> UI.visit(Paths.feed_path(ctx.company))
    |> UI.assert_text("commented on #{ctx.file.name} in the #{ctx.space.name} space")
  end

  step :assert_file_commented_on_space_feed, ctx do
    ctx
    |> UI.visit(Paths.space_path(ctx.company, ctx.space))
    |> UI.assert_text("commented on #{ctx.file.name}")
  end

  step :assert_file_deleted_on_space_feed, ctx do
    ctx
    |> UI.visit(Paths.space_path(ctx.company, ctx.space))
    |> UI.assert_text("deleted \"Some File\" from Documents & Files")
  end

  step :assert_file_deleted_on_company_feed, ctx do
    ctx
    |> UI.visit(Paths.feed_path(ctx.company))
    |> UI.assert_text("deleted \"Some File\" from Documents & Files in the Product Space space")
  end

  #
  # Notifications
  #

  step :assert_file_commented_notification_sent, ctx do
    ctx
    |> UI.login_as(ctx.other_user)
    |> NotificationsSteps.visit_notifications_page()
    |> NotificationsSteps.assert_activity_notification(%{
      author: ctx.creator,
      action: "Re: #{ctx.file.name}"
    })
  end

  #
  # Emails
  #

  step :assert_file_commented_email_sent, ctx do
    ctx
    |> EmailSteps.assert_activity_email_sent(%{
      where: ctx.space.name,
      to: ctx.other_user,
      action: "commented on: #{ctx.file.name}",
      author: ctx.creator
    })
  end

  #
  # Helpers
  #

  defp store_video_preview(ctx) do
    bytes = File.read!("test/fixtures/local_media/preview.jpg")

    %{
      filename: "video-thumbnail.jpg",
      content_type: "image/jpeg",
      size: byte_size(bytes),
      width: 16,
      height: 16,
      author_id: ctx.creator.id,
      company_id: ctx.company.id
    }
    |> Operately.BlobsFixtures.blob_fixture()
    |> Operately.BlobsFixtures.store_blob!(bytes)
  end

  defp create_file(ctx, hub, folder_id \\ nil, opts \\ []) do
    blob_attrs = Map.merge(%{author_id: ctx.creator.id, company_id: ctx.company.id}, Keyword.get(opts, :blob_attrs, %{}))
    blob = Operately.BlobsFixtures.blob_fixture(blob_attrs)
    Operately.BlobsFixtures.store_blob!(blob, Keyword.get(opts, :contents))

    {:ok, files} =
      Operately.Operations.ResourceHubFileCreating.run(ctx.creator, hub, %{
        files: [
          %{
            blob_id: blob.id,
            preview_blob_id: opts[:preview_blob_id],
            name: Keyword.get(opts, :name, "Some File"),
            description: Operately.Support.RichText.rich_text("Content")
          }
        ],
        send_to_everyone: true,
        subscription_parent_type: :resource_hub_file,
        subscriber_ids: [ctx.other_user.id],
        folder_id: folder_id
      })

    hd(files)
  end
end
