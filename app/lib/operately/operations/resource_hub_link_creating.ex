defmodule Operately.Operations.ResourceHubLinkCreating do
  alias Ecto.Multi
  alias Operately.{Activities, Repo}
  alias Operately.ResourceHubs
  alias Operately.ResourceHubs.Parent
  alias Operately.ResourceHubs.{Link, Node}
  alias Operately.Operations.Notifications.{Subscription, SubscriptionList}
  alias Operately.Search.ResourceHubIndex

  def run(author, hub, attrs) do
    Multi.new()
    |> ResourceHubs.lock_creation_destination(hub.id, attrs[:folder_id])
    |> SubscriptionList.insert(attrs)
    |> Subscription.insert(author, attrs)
    |> Multi.insert(:node, Node.changeset(%{
      resource_hub_id: hub.id,
      parent_folder_id: attrs[:folder_id],
      type: :link,
    }))
    |> Multi.insert(:link, fn changes ->
      Link.changeset(%{
        node_id: changes.node.id,
        author_id: author.id,
        name: attrs.name,
        url: attrs.url,
        description: attrs.content,
        type: attrs.type,
        subscription_list_id: changes.subscription_list.id,
      })
      |> Operately.Blobs.Attachments.track(author)
    end)
    |> SubscriptionList.update(:link)
    |> ResourceHubIndex.enqueue_resource(:search_link, :link, fn changes -> changes.link.id end)
    |> Multi.run(:link_with_node, fn _, changes ->
      link = Map.put(changes.link, :node, changes.node)
      {:ok, link}
    end)
    |> Activities.insert_sync(author.id, :resource_hub_link_created, fn changes ->
      %{
        resource_hub_id: hub.id,
        link_id: changes.link.id,
        node_id: changes.node.id,
      }
      |> Map.merge(Parent.parent_fields(hub))
    end)
    |> Repo.transaction()
    |> OperatelyWeb.Api.Subscriptions.ProjectUpdated.broadcast_result(hub.project_id)
    |> ResourceHubs.extract_created_resource(:link_with_node)
  end
end
