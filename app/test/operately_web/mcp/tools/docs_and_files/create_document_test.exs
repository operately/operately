defmodule OperatelyWeb.Mcp.Tools.DocsAndFiles.CreateDocumentTest do
  use Operately.DataCase, async: true

  alias Operately.Notifications.SubscriptionList
  alias Operately.ResourceHubs.Document
  alias Operately.Support.Factory
  alias OperatelyWeb.Mcp.Tools.DocsAndFiles.CreateDocument
  alias OperatelyWeb.Mcp.ToolConnHelper
  alias OperatelyWeb.Paths

  test "creates, reads, edits, and publishes a draft" do
    alias OperatelyWeb.Mcp.Tools.DocsAndFiles.{GetDocument, UpdateDocument, PublishDocument}
    ctx = %{} |> Factory.setup() |> Factory.add_space(:space) |> Factory.fetch_default_resource_hub(:hub, :space)
    conn = ToolConnHelper.conn(ctx)
    args = %{"space_id" => Paths.space_id(ctx.space), "name" => "Draft", "content" => "Draft body", "post_as_draft" => true}

    assert {:ok, %{document: document}} = CreateDocument.call(conn, args)
    assert {:ok, %{document: draft}} = GetDocument.call(conn, %{"document_id" => document.id})

    assert draft.state == "draft"

    assert {:ok, _} = UpdateDocument.call(conn, %{"document_id" => document.id, "name" => "Edited", "content" => "Edited body"})
    assert Repo.get!(Document, ToolConnHelper.decode_id!(document.id)).state == :draft

    assert {:ok, _} = PublishDocument.call(conn, %{"document_id" => document.id})
    assert Repo.get!(Document, ToolConnHelper.decode_id!(document.id)).state == :published
    assert {:error, :invalid_arguments} = CreateDocument.call(conn, Map.put(args, "post_as_draft", "yes"))
  end

  test "call/2 creates a document in a space hub with broadcast enabled by default" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.fetch_default_resource_hub(:hub, :space)

    assert {:ok, %{document: document}} =
             CreateDocument.call(ToolConnHelper.conn(ctx), %{
               "space_id" => Paths.space_id(ctx.space),
               "name" => "MCP Document",
               "content" => "# Document"
             })

    document =
      document.id
      |> ToolConnHelper.decode_id!()
      |> then(&Operately.Repo.get!(Document, &1))
      |> Operately.Repo.preload(:node)

    assert document.name == "MCP Document"
    assert ToolConnHelper.rich_text_to_string(document.content) == "Document"

    list = subscription_list!(document.id)

    assert list.send_to_everyone
    assert Enum.map(list.subscriptions, & &1.person_id) == [ctx.creator.id]
  end

  test "call/2 creates a document in a project hub" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.fetch_default_project_resource_hub(:hub, :project)

    assert {:ok, %{document: document}} =
             CreateDocument.call(ToolConnHelper.conn(ctx), %{
               "project_id" => Paths.project_id(ctx.project),
               "name" => "Project MCP Document",
               "content" => "Project body"
             })

    document =
      document.id
      |> ToolConnHelper.decode_id!()
      |> then(&Operately.Repo.get!(Document, &1))
      |> Operately.Repo.preload(:node)

    assert document.name == "Project MCP Document"
    assert ToolConnHelper.rich_text_to_string(document.content) == "Project body"
  end

  test "subscribes selected people from notify_person_ids" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_company_member(:other)
      |> Factory.add_space(:space)
      |> Factory.fetch_default_resource_hub(:hub, :space)

    assert {:ok, %{document: document}} =
             CreateDocument.call(ToolConnHelper.conn(ctx), %{
               "space_id" => Paths.space_id(ctx.space),
               "name" => "MCP Document",
               "content" => "Notify selected people",
               "notify_person_ids" => [Paths.person_id(ctx.other)]
             })

    list = subscription_list!(ToolConnHelper.decode_id!(document.id))

    refute list.send_to_everyone
    assert Enum.sort(Enum.map(list.subscriptions, & &1.person_id)) == Enum.sort([ctx.creator.id, ctx.other.id])
  end

  test "stores an inline mention separately from selected notification recipients" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_company_member(:mentioned)
      |> Factory.add_company_member(:invited)
      |> Factory.add_space(:space)
      |> Factory.fetch_default_resource_hub(:hub, :space)

    assert {:ok, %{document: document}} =
             CreateDocument.call(ToolConnHelper.conn(ctx), %{
               "space_id" => Paths.space_id(ctx.space),
               "name" => "Review plan",
               "content" => "Review with <@#{Paths.person_id(ctx.mentioned)}>",
               "notify_person_ids" => [Paths.person_id(ctx.invited)]
             })

    document = Repo.get!(Document, ToolConnHelper.decode_id!(document.id))
    assert Operately.RichContent.find_mentioned_ids(document.content, :decode_ids) == [ctx.mentioned.id]

    subscriptions = subscription_list!(document.id).subscriptions
    assert Enum.find(subscriptions, &(&1.person_id == ctx.mentioned.id)).type == :mentioned
    assert Enum.find(subscriptions, &(&1.person_id == ctx.invited.id)).type == :invited
  end

  test "sets send_to_everyone when notify_everyone is true" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.fetch_default_resource_hub(:hub, :space)

    assert {:ok, %{document: document}} =
             CreateDocument.call(ToolConnHelper.conn(ctx), %{
               "space_id" => Paths.space_id(ctx.space),
               "name" => "MCP Document",
               "content" => "Notify everyone",
               "notify_everyone" => true
             })

    list = subscription_list!(ToolConnHelper.decode_id!(document.id))

    assert list.send_to_everyone
  end

  test "returns invalid_arguments when hub scope is missing" do
    ctx =
      %{}
      |> Factory.setup()

    assert {:error, :invalid_arguments} =
             CreateDocument.call(ToolConnHelper.conn(ctx), %{
               "name" => "MCP Document",
               "content" => "Body"
             })
  end

  test "returns invalid_arguments for conflicting hub scopes" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)

    assert {:error, :invalid_arguments} =
             CreateDocument.call(ToolConnHelper.conn(ctx), %{
               "space_id" => Paths.space_id(ctx.space),
               "project_id" => Paths.project_id(ctx.project),
               "name" => "Invalid",
               "content" => "Body"
             })
  end

  test "returns invalid_arguments for malformed notify_person_ids" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.fetch_default_resource_hub(:hub, :space)

    assert {:error, :invalid_arguments} =
             CreateDocument.call(ToolConnHelper.conn(ctx), %{
               "space_id" => Paths.space_id(ctx.space),
               "name" => "MCP Document",
               "content" => "Body",
               "notify_person_ids" => ["definitely-not-a-valid-operately-id-%%%"]
             })
  end

  test "creates a document from Markdown tables and rejects excess cells" do
    ctx = %{} |> Factory.setup() |> Factory.add_space(:space) |> Factory.fetch_default_resource_hub(:hub, :space)
    fixtures = "test/fixtures/rich_text/tables.json" |> File.read!() |> Jason.decode!()

    for fixture <- fixtures do
      assert {:ok, %{document: result}} =
               CreateDocument.call(ToolConnHelper.conn(ctx), %{
                 "space_id" => Paths.space_id(ctx.space),
                 "name" => fixture["name"],
                 "content" => fixture["markdown"]
               })

      document = Repo.get!(Document, ToolConnHelper.decode_id!(result.id))
      table = Enum.find(document.content["content"], &(&1["type"] == "table"))
      expected = fixture["markdown"] |> String.replace_prefix("Before\n\n", "") |> String.replace_suffix("\n\nAfter", "") |> String.replace("![", "[")
      assert Operately.MD.Table.render(table) == expected
    end

    count = Repo.aggregate(Document, :count)

    assert {:error, :invalid_arguments} =
             CreateDocument.call(ToolConnHelper.conn(ctx), %{
               "space_id" => Paths.space_id(ctx.space),
               "name" => "Invalid",
               "content" => "| A |\n| --- |\n| one | two |"
             })

    assert Repo.aggregate(Document, :count) == count
  end

  defp subscription_list!(parent_id) do
    {:ok, list} = SubscriptionList.get(:system, parent_id: parent_id, opts: [preload: :subscriptions])
    list
  end
end
