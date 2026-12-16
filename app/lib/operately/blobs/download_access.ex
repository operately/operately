defmodule Operately.Blobs.DownloadAccess do
  @moduledoc "Checks private downloads against the current permissions of each live parent."

  import Ecto.Query

  alias Operately.{Comments, Projects, ProjectTemplates, Repo, ResourceHubs}
  alias Operately.Blobs.{Attachment, Blob}
  alias Operately.Companies.Company
  alias Operately.CompanyTransfers.ExportRun
  alias Operately.People.{Account, Person}
  alias Operately.Updates.Comment

  @parents %{
    "goal" => Operately.Goals.Goal,
    "goal_update" => Operately.Goals.Update,
    "kpi" => Operately.Kpis.Kpi,
    "person" => Person,
    "project" => Projects.Project,
    "project_check_in" => Projects.CheckIn,
    "milestone" => Projects.Milestone,
    "project_retrospective" => Projects.Retrospective,
    "document" => ResourceHubs.Document,
    "file" => ResourceHubs.File,
    "resource_hub" => ResourceHubs.ResourceHub,
    "link" => ResourceHubs.Link,
    "task" => Operately.Tasks.Task,
    "project_template" => ProjectTemplates.ProjectTemplate
  }

  @template_children %{
    "project_template_comment" => ProjectTemplates.Comment,
    "project_template_discussion" => ProjectTemplates.Discussion,
    "project_template_milestone" => ProjectTemplates.Milestone,
    "project_template_task" => ProjectTemplates.Task
  }

  @template_resources %{
    "project_template_document" => ProjectTemplates.ResourceDocument,
    "project_template_file" => ProjectTemplates.ResourceFile,
    "project_template_link" => ProjectTemplates.ResourceLink
  }

  def get(%Account{id: account_id}, id) do
    exports = from r in ExportRun, where: r.package_blob_id == parent_as(:blob).id and r.company_id == parent_as(:blob).company_id
    avatars = from p in Person, where: p.avatar_blob_id == parent_as(:blob).id and p.company_id == parent_as(:blob).company_id

    # Import artifacts belong to an account and may have no company or membership.
    query =
      from b in Blob,
        as: :blob,
        left_join: c in assoc(b, :company),
        left_join: p in Person,
        on: p.company_id == c.id and p.account_id == ^account_id,
        where: b.id == ^id and b.status == :uploaded,
        select: %{
          blob: b,
          person: p,
          company: struct(c, [:id]),
          export?: exists(subquery(exports)),
          avatar?: exists(subquery(avatars))
        }

    case Repo.one(query) do
      %{blob: %Blob{purpose: :company_transfer_import_artifact, account_id: ^account_id} = blob} ->
        blob

      %{blob: %Blob{purpose: :company_file} = blob} = access ->
        if allowed?(access), do: blob

      _ ->
        nil
    end
  end

  defp allowed?(%{person: person, blob: blob} = access) do
    cond do
      not Person.active?(person) -> false
      blob.attachment_state == :fresh -> blob.author_id == person.id
      access.export? -> Company.is_owner?(access.company, person)
      access.avatar? -> true
      true -> Enum.any?(parents(blob.id), fn {type, id} -> readable?(person, type, id) end)
    end
  end

  # Versions share the live document's permissions. UNION checks each document
  # once even when a file is present in hundreds of versions.
  defp parents(blob_id) do
    versions =
      from a in Attachment,
        join: v in ResourceHubs.DocumentVersion,
        on: v.id == a.resource_id,
        where: a.blob_id == ^blob_id and a.resource_type == "document_version",
        select: {"document", v.document_id}

    files = from f in ResourceHubs.File, where: f.blob_id == ^blob_id or f.preview_blob_id == ^blob_id, select: {"file", f.id}

    templates =
      from f in ProjectTemplates.ResourceFile,
        join: n in assoc(f, :node),
        where: f.blob_id == ^blob_id or f.preview_blob_id == ^blob_id,
        select: {"project_template", n.project_template_id}

    from(a in Attachment, where: a.blob_id == ^blob_id and a.resource_type != "document_version", select: {a.resource_type, a.resource_id})
    |> union(^versions)
    |> union(^files)
    |> union(^templates)
    |> Repo.all()
  end

  defp readable?(_person, _type, nil), do: false

  defp readable?(person, "message", id), do: match?({:ok, _}, Operately.Messages.get_discussion(person, id: id))

  defp readable?(person, type, id) when is_map_key(@parents, type) do
    can_view?(person, Map.fetch!(@parents, type), id)
  end

  defp readable?(person, "comment", id) do
    case Repo.get(Comment, id) do
      %Comment{entity_type: type, entity_id: parent_id} when not is_nil(parent_id) -> comment_parent?(person, type, parent_id)
      _ -> false
    end
  end

  defp readable?(person, "comment_thread", id), do: match?({:ok, _}, Comments.get_parent(person, id, :comment_thread))

  defp readable?(person, type, id) when is_map_key(@template_children, type) do
    schema = Map.fetch!(@template_children, type)
    template_id = Repo.one(from c in schema, where: c.id == ^id, select: c.project_template_id)
    readable?(person, "project_template", template_id)
  end

  defp readable?(person, type, id) when is_map_key(@template_resources, type) do
    schema = Map.fetch!(@template_resources, type)
    template_id = Repo.one(from r in schema, join: n in assoc(r, :node), where: r.id == ^id, select: n.project_template_id)
    readable?(person, "project_template", template_id)
  end

  defp readable?(_, _, _), do: false

  defp comment_parent?(person, type, id) do
    case type do
      :inline_thread -> can_view?(person, Comments.InlineThread, id)
      :kpi_entry -> can_view?(person, Operately.Kpis.KpiEntry, id)
      :project_milestone -> readable?(person, "milestone", id)
      :resource_hub_document -> readable?(person, "document", id)
      :resource_hub_file -> readable?(person, "file", id)
      :resource_hub_link -> readable?(person, "link", id)
      type when type in [:project_task, :space_task] -> readable?(person, "task", id)
      type when type in [:comment_thread, :update] -> readable?(person, "comment_thread", id)
      :message -> match?({:ok, _}, Comments.get_parent(person, id, :message))
      type when type in [:goal_update, :project_check_in, :project_retrospective] -> readable?(person, Atom.to_string(type), id)
      _ -> false
    end
  end

  defp can_view?(person, schema, id) when schema in [Projects.CheckIn, Operately.Goals.Update] do
    case schema.get(person, id: id) do
      {:ok, parent} -> OperatelyWeb.Api.Helpers.check_draft_access(parent, person) == {:ok, :allowed}
      _ -> false
    end
  end

  defp can_view?(person, schema, id), do: schema.authorized_person_ids([person.id], id: id) != []
end
