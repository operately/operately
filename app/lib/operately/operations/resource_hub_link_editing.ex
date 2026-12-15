defmodule Operately.Operations.ResourceHubLinkEditing do
  alias Ecto.Multi
  alias Operately.Repo
  alias Operately.Activities
  alias Operately.ResourceHubs.Parent
  alias Operately.ResourceHubs.Link
  alias Operately.Search.ResourceHubIndex

  def run(author, link, attrs) do
    Multi.new()
    |> Multi.update(:link, Link.changeset(link, attrs) |> Operately.Blobs.Attachments.track(author), stale_error_field: :id, force: true)
    |> ResourceHubIndex.enqueue_resource(:search_link, :link, fn changes -> changes.link.id end)
    |> Multi.run(:link_with_node, fn _, changes ->
      link = Map.put(changes.link, :node, link.node)
      {:ok, link}
    end)
    |> Activities.insert_sync(author.id, :resource_hub_link_edited, fn _changes ->
      %{
        resource_hub_id: link.resource_hub.id,
        node_id: link.node_id,
        link_id: link.id,
        previous_link: %{
          name: link.name,
          type: Atom.to_string(link.type),
          url: link.url
        },
        updated_link: %{
          name: attrs.name,
          type: to_string(attrs.type),
          url: attrs.url
        }
      }
      |> Map.merge(Parent.parent_fields(link.resource_hub))
    end)
    |> Repo.transaction()
    |> OperatelyWeb.Api.Subscriptions.ProjectUpdated.broadcast_result(link.resource_hub.project_id)
    |> case do
      {:error, :link, %{errors: [id: {_, [stale: true]}]}, _} -> {:error, :not_found}
      result -> Repo.extract_result(result, :link_with_node)
    end
  end
end
