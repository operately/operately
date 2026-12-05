defmodule OperatelyEmail.Emails.ResourceHubFileCreatedEmailTest do
  use Operately.DataCase

  import Operately.ActivitiesFixtures
  import Swoosh.TestAssertions

  alias OperatelyEmail.Emails.ResourceHubFileCreatedEmail
  alias OperatelyWeb.Paths

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_resource_hub(:hub, :space, :creator)
    |> Factory.add_folder(:folder, :hub)
    |> Factory.add_file(:root_file, :hub)
    |> Factory.add_file(:folder_file, :hub, folder: :folder)
    |> Factory.add_file(:other_folder_file, :hub, folder: :folder)
    |> then(&{:ok, &1})
  end

  test "upload subjects retain literal filenames and translate plural counts" do
    author = %{full_name: "Ana Silva"}
    parent = %{name: "Space <literal>"}
    file = %{name: ~s(File "literal")}

    for {locale, single, multiple} <- [{"en", "uploaded the file", "uploaded 3 files"}, {"pt_BR", "enviou o arquivo", "enviou 3 arquivos"}, {"nl", "uploaded the file", "uploaded 3 files"}] do
      Gettext.with_locale(OperatelyWeb.Gettext, locale, fn ->
        assert ResourceHubFileCreatedEmail.subject_text(author, parent, [file]) == ~s|(Space <literal>) Ana S. #{single} "#{file.name}"|
        assert ResourceHubFileCreatedEmail.subject_text(author, parent, [file, file, file]) == "(Space <literal>) Ana S. #{multiple}"
      end)
    end
  end

  test "immediate and buffered single-file emails point to the file and hub", ctx do
    activity = file_activity(ctx, [ctx.root_file])
    file_url = Paths.file_path(ctx.company, ctx.root_file) |> Paths.to_url()
    hub_url = Paths.resource_hub_path(ctx.company, ctx.hub) |> Paths.to_url()

    ResourceHubFileCreatedEmail.send(ctx.creator, activity)

    assert_email_sent(fn email ->
      assert email.subject =~ ctx.root_file.name
      assert email.text_body =~ "uploaded the file"
      assert email.text_body =~ file_url
      assert email.html_body =~ file_url
      true
    end)

    assert %{parent_id: parent_id, parent_type: :space, parent_name: parent_name, headline: headline, item_url: ^hub_url} =
             ResourceHubFileCreatedEmail.buffered_item(ctx.creator, activity)

    assert parent_id == ctx.space.id
    assert parent_name == ctx.space.name
    assert headline =~ ctx.root_file.name
  end

  test "immediate and buffered multi-file emails point to the folder", ctx do
    activity = file_activity(ctx, [ctx.folder_file, ctx.other_folder_file])
    folder_url = Paths.folder_path(ctx.company, ctx.folder) |> Paths.to_url()

    ResourceHubFileCreatedEmail.send(ctx.creator, activity)

    assert_email_sent(fn email ->
      assert email.subject =~ "uploaded 2 files"
      assert email.text_body =~ "uploaded 2 files"
      assert email.text_body =~ folder_url
      assert email.html_body =~ folder_url
      true
    end)

    assert %{parent_id: parent_id, parent_type: :space, parent_name: parent_name, headline: headline, item_url: ^folder_url} =
             ResourceHubFileCreatedEmail.buffered_item(ctx.creator, activity)

    assert parent_id == ctx.space.id
    assert parent_name == ctx.space.name
    assert headline =~ "uploaded 2 files"
  end

  defp file_activity(ctx, files) do
    activity_fixture(%{
      action: "resource_hub_file_created",
      author_id: ctx.creator.id,
      content: %{
        "resource_hub_id" => ctx.hub.id,
        "space_id" => ctx.space.id,
        "files" => Enum.map(files, &%{"file_id" => &1.id})
      }
    })
  end
end
