defmodule Operately.Operations.ResourceHubDocumentEditingTest do
  use Operately.DataCase
  use Operately.Support.Notifications

  alias Operately.Access.Binding
  alias Operately.Notifications
  alias Operately.Notifications.Subscription
  alias Operately.Support.RichText

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_space_member(:mike, :space)
    |> Factory.add_space_member(:bob, :space)
    |> Factory.add_space_member(:jane, :space)
    |> Factory.add_resource_hub(:hub, :space, :creator, company_access_level: Binding.no_access())
  end

  @action "resource_hub_document_edited"
  @attrs %{
    name: "new name",
    content: RichText.rich_text("Content"),
  }

  test "stores the document title on the document, not the node", ctx do
    document = create_document(ctx, true, [])
    topic = "api:document_updated:#{document.id}"
    OperatelyWeb.Endpoint.subscribe(topic)

    {:ok, document} = Operately.Operations.ResourceHubDocumentEditing.run(ctx.creator, document, @attrs)

    document = Repo.preload(document, :node, force: true)

    assert document.name == "new name"
    assert document.node.name == nil
    assert_receive %Phoenix.Socket.Broadcast{topic: ^topic, event: "event", payload: %{}}
  end

  test "editing a draft does not create an activity", ctx do
    document = create_document(ctx, true, [], post_as_draft: true)
    topic = "api:document_updated:#{document.id}"
    OperatelyWeb.Endpoint.subscribe(topic)

    {:ok, updated} =
      Operately.Operations.ResourceHubDocumentEditing.run(ctx.creator, document, @attrs)

    assert updated.name == "new name"
    assert updated.state == :draft
    assert_receive %Phoenix.Socket.Broadcast{topic: ^topic, event: "event", payload: %{}}

    refute Repo.exists?(
             from(a in Operately.Activities.Activity,
               where: a.action == ^@action and a.content["document_id"] == ^document.id
             )
           )
  end

  test "editing a published document creates an activity", ctx do
    document = create_document(ctx, true, [])

    {:ok, _} = Operately.Operations.ResourceHubDocumentEditing.run(ctx.creator, document, @attrs)

    assert get_activity(document, @action)
  end

  test "a queued edit for all subscribers skips later subscribers and opt-outs", ctx do
    document = create_document(ctx, false, [ctx.mike.id, ctx.bob.id])
    attrs = Map.put(@attrs, :edit_notification_recipients, :all_subscribers)

    assert {:ok, _} = Oban.Testing.with_testing_mode(:manual, fn ->
      Operately.Operations.ResourceHubDocumentEditing.run(ctx.creator, document, attrs)
    end)

    bob_subscription = Repo.get_by!(Subscription, subscription_list_id: document.subscription_list_id, person_id: ctx.bob.id)
    assert {:ok, _} = Notifications.update_subscription(bob_subscription, %{canceled: true})

    assert {:ok, _} = Notifications.create_subscription(%{
      subscription_list_id: document.subscription_list_id,
      person_id: ctx.jane.id,
      type: :joined,
    })

    activity = get_activity(document, @action)
    dispatch_activity_notifications(activity.id)

    assert Enum.map(fetch_notifications(activity.id), & &1.person_id) == [ctx.mike.id]
  end

  test "Editing document doesn't send notifications to anyone when there are no mentions", ctx do
    document = create_document(ctx, true, [])

    {:ok, _} = Oban.Testing.with_testing_mode(:manual, fn ->
      Operately.Operations.ResourceHubDocumentEditing.run(ctx.creator, document, @attrs)
    end)

    activity = get_activity(document, @action)

    assert notifications_count(action: @action) == 0
    dispatch_activity_notifications(activity.id)
    assert notifications_count(action: @action) == 0
  end

  test "Editing document notifies people mentioned in the current content only", ctx do
    document = create_document(ctx, false, [])

    {:ok, _} = Oban.Testing.with_testing_mode(:manual, fn ->
      Operately.Operations.ResourceHubDocumentEditing.run(ctx.creator, document, %{
        name: "new name",
        content: RichText.rich_text(mentioned_people: [ctx.mike]) |> Jason.decode!(),
      })
    end)

    activity = get_activity(document, @action)

    assert notifications_count(action: @action) == 0

    dispatch_activity_notifications(activity.id)
    notifications = fetch_notifications(activity.id, action: @action)

    assert notifications_count(action: @action) == 1
    assert hd(notifications).person_id == ctx.mike.id
    first_activity_id = activity.id

    document = Operately.Repo.reload!(document) |> Repo.preload([:resource_hub, :node], force: true)

    {:ok, _} = Oban.Testing.with_testing_mode(:manual, fn ->
      Operately.Operations.ResourceHubDocumentEditing.run(ctx.creator, document, %{
        name: "newer name",
        content: RichText.rich_text("Updated content without mentions"),
      })
    end)

    activity = get_activity(document, @action, except: first_activity_id)

    dispatch_activity_notifications(activity.id)

    assert notifications_count(action: @action) == 1
    assert fetch_notifications(activity.id, action: @action) == []
  end

  #
  # Helpers
  #

  defp create_document(ctx, send_to_everyone, people_list, opts \\ []) do
    {:ok, document} = Operately.Operations.ResourceHubDocumentCreating.run(ctx.creator, ctx.hub, %{
      name: "Some name",
      content: RichText.rich_text("Content"),
      post_as_draft: Keyword.get(opts, :post_as_draft, false),
      send_to_everyone: send_to_everyone,
      subscription_parent_type: :resource_hub_document,
      subscriber_ids: people_list,
    })
    Repo.preload(document, :resource_hub)
  end

  defp get_activity(document, action, opts \\ []) do
    document_activity_query(document, action, Keyword.get(opts, :except))
    |> Repo.one()
  end

  defp document_activity_query(document, action, nil) do
    from(a in Operately.Activities.Activity,
      where: a.action == ^action and a.content["document_id"] == ^document.id
    )
  end

  defp document_activity_query(document, action, except_id) do
    from(a in Operately.Activities.Activity,
      where: a.action == ^action and a.content["document_id"] == ^document.id and a.id != ^except_id
    )
  end
end
