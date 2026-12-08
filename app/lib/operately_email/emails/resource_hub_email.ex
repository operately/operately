defmodule OperatelyEmail.Emails.ResourceHubEmail do
  import Ecto.Query, only: [from: 2]

  alias Operately.Repo
  alias Operately.ResourceHubs.{Document, File, Link, Parent, ResourceHub}

  def load_document(id), do: load_resource(Document, id)
  def load_file(id), do: load_resource(File, id)
  def load_link(id), do: load_resource(Link, id)

  defp load_resource(_schema, nil), do: :skip

  defp load_resource(schema, id) do
    with %^schema{} = resource <- Repo.get(schema, id),
         %{resource_hub: %ResourceHub{}} = resource <- Parent.preload_child_resource_hub(resource) do
      {:ok, resource}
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
