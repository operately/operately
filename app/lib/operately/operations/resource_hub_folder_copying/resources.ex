defmodule Operately.Operations.ResourceHubFolderCopying.Resources do
  alias Operately.Repo
  alias Operately.ResourceHubs.{Document, DocumentVersion, File, Link}

  @doc """
  Copies the associated resources (documents, files,
  and links) for the given nodes.

  Returns a list of newly created resource copies.
  """
  def copy(nodes) do
    nodes
    |> separate_nodes()
    |> Enum.reduce_while({:ok, []}, fn {_, sources} = group, {:ok, acc} ->
      {resources, versions} = copy_node_children(group)

      case Operately.Blobs.Attachments.copy_folder(resources, sources, versions) do
        :ok -> {:cont, {:ok, update_subscription_list_reference(resources, sources) ++ acc}}
        error -> {:halt, error}
      end
    end)
  end

  defp copy_node_children({:documents, documents}) do
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    data = Enum.map(documents, fn d ->
      common_data(d)
      |> Map.merge(%{
        name: d.name,
        content: d.content,
        state: d.state,
        current_version: 1,
      })
    end)

    count = length(data)
    {^count, new_documents} = Repo.insert_all(Document, data, returning: true)

    version_data =
      Enum.map(new_documents, fn document ->
        %{
          id: Ecto.UUID.generate(),
          document_id: document.id,
          version_number: 1,
          title: document.name,
          content: document.content,
          editor_id: document.author_id,
          origin: :created,
          inserted_at: now
        }
      end)

    version_count = length(version_data)
    {^version_count, _} = Repo.insert_all(DocumentVersion, version_data)

    {new_documents, version_data}
  end

  defp copy_node_children({:files, files}) do
    data = Enum.map(files, fn f ->
      common_data(f)
      |> Map.merge(%{
        name: f.name,
        blob_id: f.blob_id,
        preview_blob_id: f.preview_blob_id,
        description: f.description,
      })
    end)

    count = length(data)
    {^count, new_files} = Repo.insert_all(File, data, returning: true)

    {new_files, []}
  end

  defp copy_node_children({:links, links}) do
    data = Enum.map(links, fn l ->
      common_data(l)
      |> Map.merge(%{
        name: l.name,
        url: l.url,
        description: l.description,
        type: l.type,
      })
    end)

    count = length(data)
    {^count, new_links} = Repo.insert_all(Link, data, returning: true)

    {new_links, []}
  end

  defp common_data(resource) do
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    %{
      author_id: resource.author_id,
      subscription_list_id: resource.subscription_list.id,
      node_id: resource.node_id,
      inserted_at: now,
      updated_at: now
    }
  end

  defp separate_nodes(nodes) do
    nodes
    |> Enum.reduce(%{links: [], files: [], documents: []}, fn node, acc ->
      cond do
        node.link -> Map.update!(acc, :links, &([Map.put(node.link, :node_id, node.id) | &1]))
        node.file -> Map.update!(acc, :files, &([Map.put(node.file, :node_id, node.id) | &1]))
        node.document -> Map.update!(acc, :documents, &([Map.put(node.document, :node_id, node.id) | &1]))
      end
    end)
    |> Enum.into([])
  end

  defp update_subscription_list_reference(new_resources, original_resources) do
    Enum.map(new_resources, fn resource ->
      list = find_subscription_list(original_resources, resource.subscription_list_id)
      Map.put(resource, :subscription_list, list)
    end)
  end

  defp find_subscription_list(resources, id) do
    Enum.find(resources, &(&1.subscription_list.id == id))
    |> then(&(&1.subscription_list))
  end
end
