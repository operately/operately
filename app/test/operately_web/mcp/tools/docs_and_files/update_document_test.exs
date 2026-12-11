defmodule OperatelyWeb.Mcp.Tools.DocsAndFiles.UpdateDocumentTest do
  use Operately.DataCase, async: true
  use Operately.Support.Notifications

  alias Operately.Notifications.SubscriptionList
  alias Operately.ResourceHubs.Document
  alias Operately.Operations.SubscriptionsListEditing
  alias Operately.Support.Factory
  alias OperatelyWeb.Mcp.Tools.DocsAndFiles.UpdateDocument
  alias OperatelyWeb.Mcp.ToolConnHelper
  alias OperatelyWeb.Paths

  test "omitted notification arguments notify current subscribers" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_space_member(:other, :space)
      |> Factory.fetch_default_resource_hub(:hub, :space)
      |> Factory.add_document(:document, :hub)

    {:ok, _} =
      SubscriptionsListEditing.run(subscription_list!(ctx.document.id), %{
        send_notifications_to_everyone: true,
        subscriber_ids: [ctx.creator.id, ctx.other.id]
      })

    assert {:ok, %{document: document}} =
             UpdateDocument.call(ToolConnHelper.conn(ctx), %{
               "document_id" => Paths.document_id(ctx.document),
               "name" => "Updated MCP Document",
               "content" => "# Updated Document"
             })

    document =
      document.id
      |> ToolConnHelper.decode_id!()
      |> then(&Operately.Repo.get!(Document, &1))
      |> Operately.Repo.preload(:node)

    assert document.name == "Updated MCP Document"
    assert ToolConnHelper.rich_text_to_string(document.content) == "Updated Document"

    list = subscription_list!(document.id)

    assert list.send_to_everyone
    assert Map.new(list.subscriptions, &{&1.person_id, &1.canceled}) == %{ctx.creator.id => false, ctx.other.id => false}
    assert edit_notification_recipients() == [ctx.other.id]
  end

  test "notify_person_ids selects recipients for the edit" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_space_member(:selected, :space)
      |> Factory.add_space_member(:other, :space)
      |> Factory.fetch_default_resource_hub(:hub, :space)
      |> Factory.add_document(:document, :hub)

    {:ok, _} =
      SubscriptionsListEditing.run(subscription_list!(ctx.document.id), %{
        send_notifications_to_everyone: true,
        subscriber_ids: [ctx.creator.id, ctx.selected.id, ctx.other.id]
      })

    assert {:ok, %{document: document}} =
             UpdateDocument.call(ToolConnHelper.conn(ctx), %{
               "document_id" => Paths.document_id(ctx.document),
               "name" => "Updated MCP Document",
               "content" => "# Updated Document",
               "notify_person_ids" => [Paths.person_id(ctx.selected)]
             })

    list = subscription_list!(ToolConnHelper.decode_id!(document.id))

    assert list.send_to_everyone
    assert Map.new(list.subscriptions, &{&1.person_id, &1.canceled}) == %{ctx.creator.id => false, ctx.selected.id => false, ctx.other.id => false}
    assert edit_notification_recipients() == [ctx.selected.id]
  end

  test "notify_everyone updates a draft's settings for publication" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.fetch_default_resource_hub(:hub, :space)
      |> Factory.add_document(:document, :hub, state: :draft)

    assert {:ok, %{document: document}} =
             UpdateDocument.call(ToolConnHelper.conn(ctx), %{
               "document_id" => Paths.document_id(ctx.document),
               "name" => "Updated MCP Document",
               "content" => "# Updated Document",
               "notify_everyone" => true
             })

    list = subscription_list!(ToolConnHelper.decode_id!(document.id))

    assert list.send_to_everyone
  end

  test "notify_everyone false saves a silent edit" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_space_member(:subscriber, :space)
      |> Factory.fetch_default_resource_hub(:hub, :space)
      |> Factory.add_document(:document, :hub)

    {:ok, _} =
      SubscriptionsListEditing.run(subscription_list!(ctx.document.id), %{
        send_notifications_to_everyone: false,
        subscriber_ids: [ctx.creator.id, ctx.subscriber.id]
      })

    assert {:ok, _} =
             UpdateDocument.call(ToolConnHelper.conn(ctx), %{
               "document_id" => Paths.document_id(ctx.document),
               "name" => "Updated MCP Document",
               "content" => "Updated content",
               "notify_everyone" => false
             })

    assert edit_notification_recipients() == []
    assert Map.new(subscription_list!(ctx.document.id).subscriptions, &{&1.person_id, &1.canceled}) ==
             %{ctx.creator.id => false, ctx.subscriber.id => false}
  end

  test "returns invalid_arguments for malformed notify_person_ids" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.fetch_default_resource_hub(:hub, :space)
      |> Factory.add_document(:document, :hub)

    assert {:error, :invalid_arguments} =
             UpdateDocument.call(ToolConnHelper.conn(ctx), %{
               "document_id" => Paths.document_id(ctx.document),
               "name" => "Updated MCP Document",
               "content" => "# Updated Document",
               "notify_person_ids" => ["definitely-not-a-valid-operately-id-%%%"]
             })
  end

  test "table updates create versions, and invalid tables leave content and history unchanged" do
    ctx = %{} |> Factory.setup() |> Factory.add_space(:space) |> Factory.fetch_default_resource_hub(:hub, :space) |> Factory.add_document(:document, :hub)
    markdown = "| Item | Status |\n| --- | --- |\n| **Launch** | Ready |"
    arguments = %{"document_id" => Paths.document_id(ctx.document), "name" => ctx.document.name, "content" => markdown}

    assert {:ok, _} = UpdateDocument.call(ToolConnHelper.conn(ctx), arguments)
    updated = Repo.reload!(ctx.document)
    assert Operately.MD.RichText.render(updated.content) |> String.trim() == markdown
    [current, previous] = Operately.ResourceHubs.DocumentVersion.list_for_document(updated.id)
    assert current.content == updated.content
    assert current.editor_id == ctx.creator.id
    assert previous.content == ctx.document.content

    assert {:error, :invalid_arguments} = UpdateDocument.call(ToolConnHelper.conn(ctx), %{arguments | "content" => "| A |\n| --- |\n| one | two |"})
    assert Repo.reload!(updated).content == updated.content
    assert Repo.reload!(updated).current_version == updated.current_version
    assert length(Operately.ResourceHubs.DocumentVersion.list_for_document(updated.id)) == 2
  end

  defp subscription_list!(parent_id) do
    {:ok, list} = SubscriptionList.get(:system, parent_id: parent_id, opts: [preload: :subscriptions])
    list
  end

  defp edit_notification_recipients do
    activity = Repo.get_by!(Operately.Activities.Activity, action: "resource_hub_document_edited")
    Enum.map(fetch_notifications(activity.id), & &1.person_id)
  end
end
