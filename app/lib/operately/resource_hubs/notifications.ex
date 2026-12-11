defmodule Operately.ResourceHubs.Notifications do
  alias Operately.Notifications.SubscribersLoader
  alias Operately.ResourceHubs.{Document, File, Link, Parent, ResourceHub}

  def get_document_subscribers(document_id, opts \\ []) do
    find_subscribers(Document, document_id, opts) || []
  end

  def get_document_edit_subscribers(document_id, opts \\ []) do
    document_id
    |> get_document_subscribers(opts)
    |> Document.authorized_person_ids(id: document_id)
  end

  def get_file_subscribers(file_ids, opts) do
    Enum.find_value(file_ids, [], &find_subscribers(File, &1, opts))
  end

  def get_link_subscribers(link_id, opts \\ []) do
    find_subscribers(Link, link_id, opts) || []
  end

  defp find_subscribers(schema, id, opts) do
    with {:ok, resource} <- schema.get(:system, id: id),
         %{resource_hub: %ResourceHub{} = hub} = resource <- Parent.preload_child_resource_hub(resource, people: true) do
      ignore = Keyword.get(opts, :ignore, [])
      resource = %{resource | access_context: Parent.get_access_context(hub)}
      SubscribersLoader.load_for_notifications(resource, Parent.notification_people(hub), ignore)
    else
      _ -> nil
    end
  end
end
