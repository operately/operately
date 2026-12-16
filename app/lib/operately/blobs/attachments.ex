defmodule Operately.Blobs.Attachments do
  @moduledoc """
  Tracks rich-text references inside the parent's write transaction. Callers
  authorize the destination and any copy source before building the changeset.
  Only a verified attachment can grant access through a copy or a version.
  """

  import Ecto.Changeset
  import Ecto.Query

  alias Operately.{Repo, RichContent}
  alias Operately.Blobs.Attachment

  # Keep the same parent keys for application writes, bulk copies and imports.
  @parents %{
    "comments" => {"comment", :content},
    "comment_threads" => {"comment_thread", :message},
    "goals" => {"goal", :description},
    "goal_updates" => {"goal_update", :message},
    "kpis" => {"kpi", :description},
    "messages" => {"message", :body},
    "people" => {"person", :description},
    "projects" => {"project", :description},
    "project_check_ins" => {"project_check_in", :description},
    "project_milestones" => {"milestone", :description},
    "project_retrospectives" => {"project_retrospective", :content},
    "resource_documents" => {"document", :content},
    "resource_document_versions" => {"document_version", :content},
    "resource_files" => {"file", :description},
    "resource_hubs" => {"resource_hub", :description},
    "resource_links" => {"link", :description},
    "tasks" => {"task", :description},
    "project_templates" => {"project_template", :description},
    "project_template_comments" => {"project_template_comment", :content},
    "project_template_discussions" => {"project_template_discussion", :body},
    "project_template_milestones" => {"project_template_milestone", :description},
    "project_template_tasks" => {"project_template_task", :description},
    "project_template_resource_documents" => {"project_template_document", :content},
    "project_template_resource_files" => {"project_template_file", :description},
    "project_template_resource_links" => {"project_template_link", :description}
  }

  def parents, do: @parents

  @doc "Fails on save if an operation changed rich text without configuring attachment tracking."
  def validate_tracking(changeset) do
    {_, field} = parent(changeset.data)

    prepare_on_change(changeset, field, :requires_tracking, fn cs ->
      unless {field, :attachment_tracking} in validations(cs) do
        raise "Missing attachment tracking for #{cs.data.__struct__.__schema__(:source)}.#{field}. Call Attachments.track/2, copy/2 or snapshot/2 before saving."
      end

      cs
    end)
  end

  @doc """
  On save, compares the old and new rich text. Adds a `blob_attachments` row
  for each new file and removes the row when the last reference to that file
  disappears from this resource.

  Each new file must be a completed, unused upload by `actor` or a verified
  attachment of `source`. Otherwise, the save fails.
  """
  def track(changeset, actor, source \\ nil) do
    {type, field} = parent(changeset.data)

    prepare_on_change(changeset, field, :attachment_tracking, fn cs ->
      cs = ensure_id(cs)
      content = get_field(cs, field)

      with true <- RichContent.Blob.valid_references?(content),
           {:ok, previous} <- previous_ids(cs, field),
           ids = RichContent.find_blob_ids(content),
           added = ids -- previous,
           :ok <- claim(actor, added -- verified_ids(source, added)) do
        reconcile(type, get_field(cs, :id), added, previous -- ids)
        cs
      else
        _ -> add_error(cs, field, "is invalid", validation: :attachment)
      end
    end)
  end

  def copy(changeset, source), do: track(changeset, nil, source)

  # A version records exactly the verified links from the saved document.
  # An edit must never silently verify a pre-migration reference.
  def snapshot(changeset, document) do
    prepare_on_change(changeset, :content, :attachment_tracking, fn cs ->
      cs = ensure_id(cs)
      ids = RichContent.find_blob_ids(get_field(cs, :content))
      insert_links("document_version", get_field(cs, :id), verified_ids(document, ids))
      cs
    end)
  end

  # The guard runs before tracking, so record which callbacks are registered.
  # Check the final changeset in case the operation added rich text later.
  defp prepare_on_change(changeset, field, tag, callback) do
    changeset
    |> validate_change(field, tag, fn _, _ -> [] end)
    |> prepare_changes(fn cs -> if changed?(cs, field), do: callback.(cs), else: cs end)
  end

  defp ensure_id(cs) do
    if get_field(cs, :id), do: cs, else: put_change(cs, :id, Ecto.UUID.generate())
  end

  defp previous_ids(%{action: :insert}, _field), do: {:ok, []}

  defp previous_ids(cs, field) do
    # A different editor may have removed a reference since the caller loaded it.
    with {:ok, current} <- Repo.Locking.lock_for_update(Repo, cs.data) do
      {:ok, RichContent.find_blob_ids(Map.fetch!(current, field))}
    end
  end

  defp parent(resource), do: Map.fetch!(@parents, resource.__struct__.__schema__(:source))

  defp verified_ids(nil, _ids), do: []
  defp verified_ids(_, []), do: []

  defp verified_ids(source, ids) do
    {type, _} = parent(source)
    Repo.all(from a in Attachment, where: a.resource_type == ^type and a.resource_id == ^source.id and a.blob_id in ^ids, select: a.blob_id)
  end

  defp claim(_, []), do: :ok
  defp claim(nil, _ids), do: {:error, :not_found}

  defp claim(actor, ids) do
    with {:ok, _} <- Operately.Blobs.claim_for_attachment(actor, ids), do: :ok
  end

  @doc "Copies verified references for a folder's bulk inserts, including its initial document versions."
  def copy_folder([], _, _), do: :ok

  def copy_folder([first | _] = resources, sources, versions) do
    {type, field} = parent(first)
    source_by_node = Map.new(sources, &{&1.node_id, &1.id})
    versions = Map.new(versions, &{&1.document_id, &1.id})

    references =
      for resource <- resources, blob_id <- RichContent.find_blob_ids(Map.fetch!(resource, field)) do
        {Map.fetch!(source_by_node, resource.node_id), resource.id, blob_id}
      end

    if Enum.all?(resources, &RichContent.Blob.valid_references?(Map.fetch!(&1, field))) and verified_copies?(type, references) do
      rows =
        for {_, id, blob_id} <- references,
            {parent_type, parent_id} <- [{type, id}, {"document_version", versions[id]}],
            not is_nil(parent_id) do
          %{resource_type: parent_type, resource_id: parent_id, blob_id: blob_id}
        end

      insert_rows(rows)
    else
      {:error, :not_found}
    end
  end

  defp verified_copies?(_, []), do: true

  defp verified_copies?(type, references) do
    source_ids = references |> Enum.map(&elem(&1, 0)) |> Enum.uniq()

    verified =
      from(a in Attachment, where: a.resource_type == ^type and a.resource_id in ^source_ids, select: {a.resource_id, a.blob_id})
      |> Repo.all()
      |> MapSet.new()

    Enum.all?(references, fn {source_id, _, blob_id} -> MapSet.member?(verified, {source_id, blob_id}) end)
  end

  # Only use new destination IDs backed by payloads in this import. Missing
  # payloads stay unverified. A failed upload rolls back the entire import.
  def import_links(links, uploads, company_id) do
    uploaded_ids = MapSet.new(for %{blob: %{id: id, company_id: ^company_id, purpose: :company_file}} <- uploads, do: id)
    rows = Enum.filter(links, &MapSet.member?(uploaded_ids, &1.blob_id))
    ids = rows |> Enum.map(& &1.blob_id) |> Enum.uniq()

    if ids != [] do
      Repo.update_all(from(b in Operately.Blobs.Blob, where: b.id in ^ids), set: [attachment_state: :claimed])
      insert_rows(rows)
    end

    :ok
  end

  defp reconcile(type, id, added, removed) do
    if removed != [] do
      Repo.delete_all(from a in Attachment, where: a.resource_type == ^type and a.resource_id == ^id and a.blob_id in ^removed)
    end

    insert_links(type, id, added)
  end

  defp insert_links(_, _, []), do: :ok

  defp insert_links(type, id, ids) do
    ids |> Enum.map(&%{resource_type: type, resource_id: id, blob_id: &1}) |> insert_rows()
  end

  defp insert_rows(rows) do
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    rows
    |> Enum.map(&Map.merge(&1, %{inserted_at: now, updated_at: now}))
    |> Enum.chunk_every(1000)
    |> Enum.each(&Repo.insert_all(Attachment, &1))
  end
end
