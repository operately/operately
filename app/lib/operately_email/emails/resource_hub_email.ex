defmodule OperatelyEmail.Emails.ResourceHubEmail do
  import Ecto.Query, only: [from: 2]

  alias Operately.Repo
  alias Operately.ResourceHubs.{Document, File, Link, Parent, ResourceHub}

  def load_document(id, opts \\ []) do
    with_deleted = Keyword.get(opts, :with_deleted, false)

    Document.get!(:system, id: id, opts: [with_deleted: with_deleted])
    |> Parent.preload_child_resource_hub(with_deleted: with_deleted)
  end

  def load_file(id) do
    with %File{} = file <- Repo.get(File, id),
         %{resource_hub: %ResourceHub{}} = file <- Parent.preload_child_resource_hub(file) do
      {:ok, file}
    else
      _ -> :skip
    end
  end

  def load_link(id) do
    with %Link{} = link <- Repo.get(Link, id),
         %{resource_hub: %ResourceHub{}} = link <- Parent.preload_child_resource_hub(link) do
      {:ok, link}
    else
      _ -> :skip
    end
  end

  def load_files(file_ids) do
    from(f in File,
      join: n in assoc(f, :node),
      join: hub in assoc(n, :resource_hub),
      where: f.id in ^file_ids and is_nil(n.deleted_at),
      preload: [node: {n, [:parent_folder, resource_hub: {hub, [:space, project: :group, goal: :group]}]}]
    )
    |> Repo.all()
    |> Enum.map(fn file -> %{file | resource_hub: file.node.resource_hub} end)
  end

  def parent(resource) do
    Parent.notification_parent(resource.resource_hub)
  end
end
