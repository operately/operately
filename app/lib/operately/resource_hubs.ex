defmodule Operately.ResourceHubs do
  import Ecto.Query, warn: false

  alias Operately.Repo
  alias Operately.Repo.Locking
  alias Operately.Goals.Goal
  alias Operately.Groups.Group
  alias Operately.Projects.Project
  alias Operately.ResourceHubs.{ResourceHub, Folder, Node, Document, DocumentVersion, File, Link, Summary}

  def list_summaries(me, %Group{} = space) do
    ResourceHub.list(me, space_id: space.id, opts: [order_by: [asc: :position, asc: :inserted_at, asc: :id]])
    |> Enum.map(&Summary.build(&1, space.default_resource_hub_id))
  end

  def list_resource_hubs(%Group{} = space) do
    from(r in ResourceHub, where: r.space_id == ^space.id)
    |> Repo.all()
  end

  def list_resource_hubs(%Project{} = project) do
    from(r in ResourceHub, where: r.project_id == ^project.id)
    |> Repo.all()
  end

  def list_resource_hubs(%Goal{} = goal) do
    from(r in ResourceHub, where: r.goal_id == ^goal.id)
    |> Repo.all()
  end

  defdelegate create_resource_hub(creator, parent, attrs), to: Operately.Operations.ResourceHubCreating, as: :run

  #
  # Folders
  #

  def validate_parent_folder(_person, _hub_id, nil), do: {:ok, nil}

  def validate_parent_folder(person, hub_id, folder_id) do
    with {:ok, folder} <- Folder.get(person, id: folder_id, opts: [preload: :node]),
         true <- folder.node.resource_hub_id == hub_id do
      {:ok, folder}
    else
      _ -> {:error, :not_found}
    end
  end

  def lock_creation_destination(multi, hub_id, folder_id) do
    Ecto.Multi.run(multi, :destination, fn repo, _ ->
      with {:ok, _} <- Locking.lock_resource_hub(repo, hub_id) do
        verify_parent_folder(repo, hub_id, folder_id)
      end
    end)
  end

  def extract_created_resource({:error, :destination, :not_found, _}, _key), do: {:error, :not_found}
  def extract_created_resource(result, key), do: Repo.extract_result(result, key)

  @doc "Checks that a destination still exists after the caller has locked the hub."
  def verify_parent_folder(_repo, _hub_id, nil), do: {:ok, nil}

  def verify_parent_folder(repo, hub_id, folder_id) do
    query = from f in Folder, join: n in assoc(f, :node), where: f.id == ^folder_id and n.resource_hub_id == ^hub_id
    if repo.exists?(query), do: {:ok, folder_id}, else: {:error, :not_found}
  end

  def list_folders(resource_hub = %ResourceHub{}) do
    from(f in Folder,
      join: n in assoc(f, :node),
      preload: [node: n],
      where: n.resource_hub_id == ^resource_hub.id,
      select: f
    )
    |> Repo.all()
  end

  def list_folders(folder = %Folder{}) do
    from(f in Folder,
      join: n in assoc(f, :node),
      preload: [node: n],
      where: n.parent_folder_id == ^folder.id,
      select: f
    )
    |> Repo.all()
  end

  def create_folder(attrs \\ %{}) do
    %Folder{}
    |> Folder.changeset(attrs)
    |> Repo.insert()
  end

  #
  # Documents
  #

  def list_documents(resource_hub = %ResourceHub{}) do
    from(d in Document,
      join: n in assoc(d, :node),
      preload: [node: n],
      where: n.resource_hub_id == ^resource_hub.id,
      select: d
    )
    |> Repo.all()
  end

  def list_documents(folder = %Folder{}) do
    from(d in Document,
      join: n in assoc(d, :node),
      preload: [node: n],
      where: n.parent_folder_id == ^folder.id,
      select: d
    )
    |> Repo.all()
  end

  def create_document(attrs \\ %{}) do
    %Document{}
    |> Document.changeset(attrs)
    |> Operately.Blobs.Attachments.track(nil)
    |> Repo.insert()
  end

  def create_document_version(attrs \\ %{}) do
    attrs
    |> DocumentVersion.changeset()
    |> Operately.Blobs.Attachments.snapshot(%Document{id: attrs[:document_id] || attrs["document_id"]})
    |> Repo.insert()
  end

  #
  # Files
  #

  def list_files(resource_hub = %ResourceHub{}) do
    from(f in File,
      join: n in assoc(f, :node),
      preload: [node: n],
      where: n.resource_hub_id == ^resource_hub.id,
      select: f
    )
    |> Repo.all()
  end

  def list_files(folder = %Folder{}) do
    from(f in File,
      join: n in assoc(f, :node),
      preload: [node: n],
      where: n.parent_folder_id == ^folder.id,
      select: f
    )
    |> Repo.all()
  end

  def create_file(attrs \\ %{}) do
    %File{}
    |> File.changeset(attrs)
    |> Operately.Blobs.Attachments.track(nil)
    |> Repo.insert()
  end

  #
  # Links
  #

  def list_links(resource_hub = %ResourceHub{}) do
    from(l in Link,
      join: n in assoc(l, :node),
      preload: [node: n],
      where: n.resource_hub_id == ^resource_hub.id,
      select: l
    )
    |> Repo.all()
  end

  def list_links(folder = %Folder{}) do
    from(l in Link,
      join: n in assoc(l, :node),
      preload: [node: n],
      where: n.parent_folder_id == ^folder.id,
      select: l
    )
    |> Repo.all()
  end

  def create_link(attrs \\ %{}) do
    %Link{}
    |> Link.changeset(attrs)
    |> Operately.Blobs.Attachments.track(nil)
    |> Repo.insert()
  end

  #
  # Nodes
  #

  def get_node!(id), do: Repo.get!(Node, id)

  def count_children(resource_hub = %ResourceHub{}) do
    from(n in Node, where: n.resource_hub_id == ^resource_hub.id)
    |> Repo.aggregate(:count, :id)
  end

  def count_children(folder = %Folder{}) do
    from(n in Node, where: n.parent_folder_id == ^folder.id)
    |> Repo.aggregate(:count, :id)
  end

  @doc """
  Counts documents, files, and links in the parent's resource hub that are
  visible to the viewer. Folders are excluded. Draft documents are counted
  only for their author, matching list visibility.
  """
  def count_visible_docs_and_files(%Project{id: project_id}, viewer) do
    visible_docs_and_files_query()
    |> where([_n, hub], hub.project_id == ^project_id)
    |> where_visible_to(viewer.id)
    |> Repo.aggregate(:count)
  end

  def count_visible_docs_and_files(%Goal{id: goal_id}, viewer) do
    visible_docs_and_files_query()
    |> where([_n, hub], hub.goal_id == ^goal_id)
    |> where_visible_to(viewer.id)
    |> Repo.aggregate(:count)
  end

  defp visible_docs_and_files_query do
    from(n in Node,
      join: hub in assoc(n, :resource_hub),
      left_join: document in assoc(n, :document),
      where: n.type != :folder
    )
  end

  defp where_visible_to(query, viewer_id) do
    from([n, _hub, document] in query,
      where: n.type != :document or document.state == :published or document.author_id == ^viewer_id
    )
  end

  def create_node(attrs \\ %{}) do
    %Node{}
    |> Node.changeset(attrs)
    |> Repo.insert()
  end

  def update_node(%Node{} = node, attrs) do
    node
    |> Node.changeset(attrs)
    |> Repo.update()
  end
end
