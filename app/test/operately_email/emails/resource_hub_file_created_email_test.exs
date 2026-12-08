defmodule OperatelyEmail.Emails.ResourceHubFileCreatedEmailTest do
  use Operately.DataCase

  import Operately.ActivitiesFixtures

  alias Operately.Operations.ResourceHubFileDeleting
  alias OperatelyEmail.Emails.ResourceHubFileCreatedEmail
  alias OperatelyWeb.Paths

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

  test "queued upload emails link to surviving files and skip when all are deleted" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_folder(:folder, :hub)
      |> Factory.add_file(:first, :hub, folder: :folder)
      |> Factory.add_file(:second, :hub, folder: :folder)

    activity =
      activity_fixture(%{
        action: "resource_hub_file_created",
        author_id: ctx.creator.id,
        content: %{
          "resource_hub_id" => ctx.hub.id,
          "space_id" => ctx.space.id,
          "files" => [%{"file_id" => ctx.first.id}, %{"file_id" => ctx.second.id}]
        }
      })

    item = ResourceHubFileCreatedEmail.buffered_item(ctx.creator, activity)
    assert item.item_url == Paths.to_url(Paths.folder_path(ctx.company, ctx.folder))

    first = Repo.preload(ctx.first, [:node, :resource_hub])
    assert {:ok, _} = ResourceHubFileDeleting.run(ctx.creator, first)
    item = ResourceHubFileCreatedEmail.buffered_item(ctx.creator, activity)
    assert item.headline == ~s(uploaded the file "#{ctx.second.name}")

    second = Repo.preload(ctx.second, [:node, :resource_hub])
    assert {:ok, _} = ResourceHubFileDeleting.run(ctx.creator, second)
    assert :skip = ResourceHubFileCreatedEmail.buffered_item(ctx.creator, activity)
    assert :skip = ResourceHubFileCreatedEmail.send(ctx.creator, activity)
  end
end
