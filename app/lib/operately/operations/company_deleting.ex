defmodule Operately.Operations.CompanyDeleting do
  alias Operately.Repo
  alias Operately.Companies.Company
  alias Operately.Kpis.Kpi
  alias Operately.Messages.{Message, MessagesBoard}
  alias Operately.ProjectTemplates.{ResourceDocument, ResourceFile, ResourceFolder, ResourceLink, ResourceNode}
  alias Operately.ResourceHubs.DocumentVersion
  import Ecto.Query

  def run(%Company{} = company) do
    Repo.transaction(fn ->
      delete_project_tasks(company)
      delete_space_discussions(company)
      delete_document_versions(company)
      delete_project_template_resources(company)
      delete_kpis(company)

      case Repo.delete(company) do
        {:ok, res} -> res
        {:error, reason} -> Repo.rollback(reason)
      end
    end)
  end

  def run(company_id) do
    case Operately.Repo.get(Company, company_id) do
      nil -> {:error, :not_found}
      company -> run(company)
    end
  end

  # Extra step to delete tasks necessary to avoid cascade deletion constraint errors
  defp delete_project_tasks(company) do
    Operately.Tasks.Task
    |> join(:left, [t], p in Operately.Projects.Project, on: p.id == t.project_id, as: :project)
    |> join(:left, [t], s in Operately.Groups.Group, on: s.id == t.space_id, as: :space)
    |> where([project: p, space: s], p.company_id == ^company.id or s.company_id == ^company.id)
    |> Repo.all()
    |> Enum.each(fn t ->
      {:ok, _} = Repo.delete(t)
    end)
  end

  # Extra step to delete discussions necessary to avoid cascade deletion constraint errors
  defp delete_space_discussions(company) do
    board_ids =
      from(b in MessagesBoard,
        join: s in Operately.Groups.Group,
        on: s.id == b.space_id,
        where: s.company_id == ^company.id,
        select: b.id
      )
      |> Repo.all()

    message_ids =
      from(m in Message,
        where: m.messages_board_id in ^board_ids,
        select: m.id
      )
      |> Repo.all()

    {_count, comment_ids} = Operately.Updates.delete_comments(message_ids)
    {_count, _reaction_ids} = Operately.Updates.delete_reactions(message_ids ++ comment_ids)

    from(b in MessagesBoard, where: b.id in ^board_ids)
    |> Repo.delete_all()
  end

  # Extra step so document versions are gone before people/documents cascade-delete
  defp delete_document_versions(company) do
    document_ids =
      from(d in Operately.ResourceHubs.Document,
        join: n in assoc(d, :node),
        join: h in assoc(n, :resource_hub),
        left_join: s in assoc(h, :space),
        left_join: p in assoc(h, :project),
        left_join: g in assoc(h, :goal),
        where: s.company_id == ^company.id or p.company_id == ^company.id or g.company_id == ^company.id,
        select: d.id
      )
      |> Repo.all()

    from(v in DocumentVersion, where: v.document_id in ^document_ids)
    |> Repo.delete_all()
  end

  # Extra step so template Docs & Files are gone before node/folder cascade-delete
  defp delete_project_template_resources(company) do
    node_ids = project_template_node_ids(company)

    delete_by_node_id(ResourceDocument, node_ids)
    delete_by_node_id(ResourceFile, node_ids)
    delete_by_node_id(ResourceLink, node_ids)

    from(n in ResourceNode, where: n.id in subquery(node_ids))
    |> Repo.update_all(set: [parent_folder_id: nil])

    from(f in ResourceFolder, where: f.node_id in subquery(node_ids))
    |> Repo.delete_all()
  end

  defp project_template_node_ids(company) do
    from(n in ResourceNode,
      join: t in assoc(n, :project_template),
      where: t.company_id == ^company.id,
      select: n.id
    )
  end

  defp delete_by_node_id(schema, node_ids) do
    from(row in schema, where: row.node_id in subquery(node_ids))
    |> Repo.delete_all()
  end

  # Delete KPI history before the company cascade updates its references to people.
  defp delete_kpis(company) do
    from(k in Kpi, join: s in assoc(k, :space), where: s.company_id == ^company.id)
    |> Repo.delete_all()
  end
end
