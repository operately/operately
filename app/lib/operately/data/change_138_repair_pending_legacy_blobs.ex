defmodule Operately.Data.Change138RepairPendingLegacyBlobs do
  @moduledoc "Repairs referenced legacy uploads that older clients left pending and change 137 skipped."

  import Ecto.Query
  alias Operately.Repo

  @batch_size 250

  # Scan documents before versions so subsequent edits snapshot the backfilled links.
  @sources [
    {"comments", "comment", :content},
    {"comment_threads", "comment_thread", :message},
    {"goals", "goal", :description},
    {"goal_updates", "goal_update", :message},
    {"kpis", "kpi", :description},
    {"messages", "message", :body},
    {"people", "person", :description},
    {"projects", "project", :description},
    {"project_check_ins", "project_check_in", :description},
    {"project_milestones", "milestone", :description},
    {"project_retrospectives", "project_retrospective", :content},
    {"resource_documents", "document", :content},
    {"resource_document_versions", "document_version", :content},
    {"resource_files", "file", :description},
    {"resource_hubs", "resource_hub", :description},
    {"resource_links", "link", :description},
    {"tasks", "task", :description},
    {"project_templates", "project_template", :description},
    {"project_template_comments", "project_template_comment", :content},
    {"project_template_discussions", "project_template_discussion", :body},
    {"project_template_milestones", "project_template_milestone", :description},
    {"project_template_tasks", "project_template_task", :description},
    {"project_template_resource_documents", "project_template_document", :content},
    {"project_template_resource_files", "project_template_file", :description},
    {"project_template_resource_links", "project_template_link", :description}
  ]

  @direct_sources [
    {"people", :avatar_blob_id},
    {"resource_files", :blob_id},
    {"resource_files", :preview_blob_id},
    {"project_template_resource_files", :blob_id},
    {"project_template_resource_files", :preview_blob_id}
  ]

  def run do
    # Keep blobs pending until every parent (including document versions) has a link.
    @sources
    |> Enum.reduce(MapSet.new(), &backfill/2)
    |> Enum.chunk_every(3000)
    |> Enum.each(fn ids ->
      # An edit may have removed the last link since its batch committed.
      from(b in pending(), join: a in "blob_attachments", on: a.blob_id == b.id, where: b.id in ^ids)
      |> Repo.update_all(set: [status: "uploaded"])
    end)

    Enum.each(@direct_sources, &repair_direct/1)
  end

  defp pending do
    from b in "blobs", where: b.status == "pending" and b.attachment_state == "legacy" and not is_nil(b.company_id)
  end

  defp repair_direct({table, field}) do
    parents = from(r in table, select: %{blob_id: field(r, ^field)}) |> with_company(table)

    from(b in pending(), join: p in subquery(parents), on: b.id == p.blob_id and b.company_id == p.company_id)
    |> Repo.update_all(set: [status: "uploaded"])
  end

  defp backfill({table, kind, field}, matched) do
    from(r in table,
      where: like(type(field(r, ^field), :string), "%\"blob\"%"),
      order_by: r.id,
      limit: @batch_size,
      select: %{id: r.id, content: field(r, ^field)},
      lock: fragment("FOR UPDATE OF ?", r)
    )
    |> with_company(table)
    |> batch(kind, nil, matched)
  end

  defp batch(query, kind, cursor, matched) do
    page = if cursor, do: where(query, [r], r.id > ^cursor), else: query

    # Hold the same parent lock as normal edits until the links are saved.
    {:ok, {rows, matched}} =
      Repo.transaction(
        fn ->
          rows = Repo.all(page, timeout: :infinity)
          refs = for row <- rows, id <- Enum.uniq(references(row.content)), do: {row.id, row.company_id, id}
          ids = refs |> Enum.chunk_every(3000) |> Enum.flat_map(&insert_links(kind, &1))
          {rows, Enum.into(ids, matched)}
        end,
        timeout: :infinity
      )

    if length(rows) == @batch_size, do: batch(query, kind, List.last(rows).id, matched), else: matched
  end

  defp insert_links(kind, refs) do
    ids = Enum.map(refs, &elem(&1, 2))

    uploads =
      from(b in pending(),
        where: b.id in ^ids,
        select: {b.id, b.company_id}
      )
      |> Repo.all()
      |> MapSet.new()

    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    links =
      for {parent_id, company_id, blob_id} <- refs, {blob_id, company_id} in uploads do
        %{id: Ecto.UUID.bingenerate(), resource_type: kind, resource_id: parent_id, blob_id: blob_id, inserted_at: now, updated_at: now}
      end

    Repo.insert_all("blob_attachments", links, on_conflict: :nothing)
    Enum.map(links, & &1.blob_id)
  end

  defp with_company(query, table) when table in ~w(people goals projects project_templates) do
    from r in query, select_merge: %{company_id: r.company_id}
  end

  defp with_company(query, "comments") do
    from r in query, left_join: p in "people", on: p.id == r.author_id, select_merge: %{company_id: p.company_id}
  end

  defp with_company(query, "comment_threads") do
    from r in query,
      left_join: a in "activities",
      on: r.parent_type == "activity" and a.id == r.parent_id,
      left_join: p in "people",
      on: p.id == coalesce(a.author_id, r.author_id),
      select_merge: %{company_id: p.company_id}
  end

  defp with_company(query, "goal_updates") do
    from r in query, left_join: g in "goals", on: g.id == r.goal_id, select_merge: %{company_id: g.company_id}
  end

  defp with_company(query, "kpis") do
    from r in query, left_join: s in "groups", on: s.id == r.space_id, select_merge: %{company_id: s.company_id}
  end

  defp with_company(query, table) when table in ~w(project_check_ins project_milestones project_retrospectives) do
    from r in query, left_join: p in "projects", on: p.id == r.project_id, select_merge: %{company_id: p.company_id}
  end

  defp with_company(query, "tasks") do
    from r in query, left_join: p in "projects", on: p.id == r.project_id, left_join: s in "groups", on: s.id == r.space_id, select_merge: %{company_id: coalesce(p.company_id, s.company_id)}
  end

  defp with_company(query, "messages") do
    from r in query,
      left_join: p in "projects",
      on: p.id == r.project_id,
      left_join: g in "goals",
      on: g.id == r.goal_id,
      left_join: b in "messages_boards",
      on: b.id == r.messages_board_id,
      left_join: s in "groups",
      on: s.id == b.space_id,
      select_merge: %{company_id: coalesce(p.company_id, coalesce(g.company_id, s.company_id))}
  end

  defp with_company(query, "project_template_resource_" <> _) do
    from r in query,
      left_join: n in "project_template_resource_nodes",
      on: n.id == r.node_id,
      left_join: t in "project_templates",
      on: t.id == n.project_template_id,
      select_merge: %{company_id: t.company_id}
  end

  defp with_company(query, "project_template_" <> _) do
    from r in query, left_join: t in "project_templates", on: t.id == r.project_template_id, select_merge: %{company_id: t.company_id}
  end

  defp with_company(query, "resource_hubs"), do: hub_company(query)

  defp with_company(query, "resource_document_versions") do
    from(r in query, left_join: d in "resource_documents", on: d.id == r.document_id)
    |> with_company("resource_documents")
  end

  defp with_company(query, "resource_" <> _) do
    from([..., item] in query, left_join: n in "resource_nodes", on: n.id == item.node_id, left_join: h in "resource_hubs", on: h.id == n.resource_hub_id)
    |> hub_company()
  end

  defp hub_company(query) do
    from [..., h] in query,
      left_join: g in "goals",
      on: g.id == h.goal_id,
      left_join: p in "projects",
      on: p.id == h.project_id,
      left_join: s in "groups",
      on: s.id == h.space_id,
      select_merge: %{company_id: coalesce(g.company_id, coalesce(p.company_id, s.company_id))}
  end

  # Historical editors stored UUIDs, short IDs, URLs, and {id, url} sources.
  # Never link a node whose displayed file disagrees with its ID.
  defp references(%{"type" => "blob", "attrs" => attrs}) when is_map(attrs) do
    ids =
      case attrs["src"] do
        %{"id" => id} = src when is_binary(id) -> [decode(id), source_id(src["url"])]
        src -> [source_id(src)]
      end

    case [decode(attrs["id"]) | ids] |> Enum.reject(&(&1 == :absent)) |> Enum.uniq() do
      [id] when is_binary(id) -> [id]
      _ -> []
    end
  end

  defp references(%{"type" => "blob"}), do: []
  defp references(%{"content" => nodes}) when is_list(nodes), do: Enum.flat_map(nodes, &references/1)
  defp references(_), do: []

  defmodule Base62 do
    use CustomBase, ~c"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
  end

  defp source_id(src) when is_binary(src), do: src |> String.split("/blobs/") |> List.last() |> decode()
  defp source_id(nil), do: :absent
  defp source_id(_), do: nil

  @uuid_limit Integer.pow(2, 128)
  defp decode(nil), do: :absent

  defp decode(id) when is_binary(id) do
    case Ecto.UUID.dump(id) do
      {:ok, uuid} ->
        uuid

      :error ->
        short = id |> String.split("-") |> List.last()

        with true <- byte_size(short) in 1..22, {:ok, n} when n < @uuid_limit <- Base62.decode(short) do
          <<n::128>>
        else
          _ -> nil
        end
    end
  end

  defp decode(_), do: nil
end
