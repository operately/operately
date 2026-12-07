defmodule OperatelyWeb.Mcp.Tools.DocsAndFiles.PublishDocumentTest do
  use Operately.DataCase, async: true
  use Operately.Support.Notifications

  alias Operately.Activities.Activity
  alias Operately.Notifications.SubscriptionList
  alias Operately.ResourceHubs.Document
  alias Operately.Support.Factory
  alias OperatelyWeb.Mcp.Tools.DocsAndFiles.{CreateDocument, PublishDocument, UpdateDocument}
  alias OperatelyWeb.Mcp.ToolConnHelper
  alias OperatelyWeb.Paths

  test "call/2 publishes a draft document" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.fetch_default_resource_hub(:hub, :space)
      |> Factory.add_document(:document, :hub, state: :draft)

    assert {:ok, %{document: document}} =
             PublishDocument.call(ToolConnHelper.conn(ctx), %{
               "document_id" => Paths.document_id(ctx.document),
               "name" => "Published MCP Document",
               "content" => "# Published"
             })

    document =
      document.id
      |> ToolConnHelper.decode_id!()
      |> then(&Operately.Repo.get!(Document, &1))
      |> Operately.Repo.preload(:node)

    assert document.state == :published
    assert document.name == "Published MCP Document"
    assert ToolConnHelper.rich_text_to_string(document.content) == "Published"
  end

  test "subscribes selected people from notify_person_ids" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_company_member(:other)
      |> Factory.add_space(:space)
      |> Factory.fetch_default_resource_hub(:hub, :space)
      |> Factory.add_document(:document, :hub, state: :draft)

    assert {:ok, %{document: document}} =
             PublishDocument.call(ToolConnHelper.conn(ctx), %{
               "document_id" => Paths.document_id(ctx.document),
               "notify_person_ids" => [Paths.person_id(ctx.other)]
             })

    list = subscription_list!(ToolConnHelper.decode_id!(document.id))

    refute list.send_to_everyone
    assert Enum.any?(list.subscriptions, &(&1.person_id == ctx.other.id and not &1.canceled))
  end

  test "publishes with the audience saved on the draft when notification options are omitted" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_space_member(:selected, :space)
      |> Factory.add_space_member(:teammate, :space)
      |> Factory.add_company_member(:outsider)
      |> Factory.fetch_default_resource_hub(:hub, :space)

    conn = ToolConnHelper.conn(ctx)
    draft_inputs = %{"space_id" => Paths.space_id(ctx.space), "name" => "Release notes", "content" => "Draft body", "post_as_draft" => true}

    for {notification_inputs, recipients} <- [
          {%{}, [ctx.selected.id, ctx.teammate.id]},
          {%{"notify_person_ids" => [Paths.person_id(ctx.selected)]}, [ctx.selected.id]},
          {%{"notify_person_ids" => []}, []}
        ] do
      assert {:ok, %{document: draft}} = CreateDocument.call(conn, Map.merge(draft_inputs, notification_inputs))
      draft_id = ToolConnHelper.decode_id!(draft.id)

      assert {:ok, _} = UpdateDocument.call(conn, %{"document_id" => draft.id, "name" => "Final release notes", "content" => "Final body"})
      assert Repo.get!(Document, draft_id).state == :draft
      refute publication_activity(draft_id)

      assert {:ok, _} =
               Oban.Testing.with_testing_mode(:manual, fn ->
                 PublishDocument.call(conn, %{"document_id" => draft.id})
               end)

      assert Repo.get!(Document, draft_id).state == :published
      assert %Activity{} = activity = publication_activity(draft_id)
      dispatch_activity_notifications(activity.id)
      assert Enum.sort(Enum.map(fetch_notifications(activity.id), & &1.person_id)) == Enum.sort(recipients)
    end
  end

  test "sets send_to_everyone when notify_everyone is true" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.fetch_default_resource_hub(:hub, :space)
      |> Factory.add_document(:document, :hub, state: :draft)

    assert {:ok, %{document: document}} =
             PublishDocument.call(ToolConnHelper.conn(ctx), %{
               "document_id" => Paths.document_id(ctx.document),
               "notify_everyone" => true
             })

    list = subscription_list!(ToolConnHelper.decode_id!(document.id))

    assert list.send_to_everyone
  end

  test "returns invalid_arguments for malformed notify_person_ids" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.fetch_default_resource_hub(:hub, :space)
      |> Factory.add_document(:document, :hub, state: :draft)

    assert {:error, :invalid_arguments} =
             PublishDocument.call(ToolConnHelper.conn(ctx), %{
               "document_id" => Paths.document_id(ctx.document),
               "notify_person_ids" => ["definitely-not-a-valid-operately-id-%%%"]
             })
  end

  defp subscription_list!(parent_id) do
    {:ok, list} = SubscriptionList.get(:system, parent_id: parent_id, opts: [preload: :subscriptions])
    list
  end

  defp publication_activity(document_id) do
    Repo.one(from(a in Activity, where: a.action == "resource_hub_document_created" and a.content["document_id"] == ^document_id))
  end
end
