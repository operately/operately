defmodule Operately.Kpis do
  import Ecto.Query, warn: false

  alias Operately.Repo
  alias Operately.Goals.Goal
  alias Operately.Kpis.{Kpi, KpiAnnotation, KpiEntry, KpiEntryEdit}

  @kpi_actions [
    "kpi_created",
    "kpi_edited",
    "kpi_goal_link_changed",
    "kpi_deleted",
    "kpi_entry_logged",
    "kpi_entry_edited",
    "kpi_entry_deleted",
    "kpi_entry_commented",
    "kpi_annotation_added",
    "kpi_annotation_edited",
    "kpi_annotation_deleted"
  ]

  def kpi_actions, do: @kpi_actions

  def in_company(company_id, space_id) do
    query = from k in Kpi, join: s in assoc(k, :space), as: :space, where: s.company_id == ^company_id
    if space_id, do: where(query, [k], k.space_id == ^space_id), else: query
  end

  def visible_in_company(person, space_id) do
    in_company(person.company_id, space_id)
    |> Operately.Access.Filters.filter_by_view_access(person.id, named_binding: :space)
  end

  def list_kpis(space_id) do
    from(k in Kpi, where: k.space_id == ^space_id, order_by: k.name)
    |> Repo.all()
  end

  @doc """
  Lists a space's KPIs ready to be rendered in a list: champion preloaded, and a
  bounded window of recent history per KPI. Every place that lists KPIs uses this
  so they all plot the same series.
  """
  def list_kpis_with_recent_entries(space_id) do
    list_kpis(space_id)
    |> Repo.preload(:champion)
    |> load_recent_entries()
  end

  def get_kpi(id), do: Repo.get(Kpi, id)
  def get_kpi!(id), do: Repo.get!(Kpi, id)

  @doc "Loads the goals this KPI measures, their matching targets, and any parents visible to the viewer."
  def load_measured_goals(kpi, person) do
    visible_goals =
      Goal
      |> Goal.scope_company(person.company_id)
      |> Operately.Access.Filters.filter_by_view_access(person.id)

    targets = from t in Operately.Goals.targets_with_current_values(person), where: t.kpi_id == ^kpi.id

    goals =
      from(g in visible_goals,
        join: t in subquery(targets), on: t.goal_id == g.id,
        order_by: [g.name, g.id, t.index, t.id],
        preload: [targets: t, parent_goal: ^visible_goals]
      )
      |> Repo.all()

    %{kpi | measured_goals: goals}
  end

  def get_entry(id), do: Repo.get(KpiEntry, id)

  def list_entries(kpi_id) do
    from(e in KpiEntry, where: e.kpi_id == ^kpi_id, order_by: [e.period, e.inserted_at, e.id])
    |> Repo.all()
  end

  def preload_entry_history(entries) when is_list(entries) do
    edits_query = from(edit in KpiEntryEdit, order_by: [desc: edit.inserted_at])

    entries
    |> Repo.preload(:recorded_by)
    |> Repo.preload(edits: {edits_query, [:edited_by]})
  end

  def list_annotations(kpi_id) do
    from(a in KpiAnnotation, where: a.kpi_id == ^kpi_id, order_by: [asc: a.date, asc: a.inserted_at])
    |> Repo.all()
  end

  def get_annotation(id), do: Repo.get(KpiAnnotation, id)

  # How much history a list view carries per KPI: enough to plot a trend
  # inline, without the cost of loading the whole series for every KPI.
  @recent_entries_limit 12

  @doc """
  Loads the most recent entries of each KPI (oldest -> newest) into its `:entries`
  association, and its latest one into the virtual `:latest_entry` field. Uses a
  single query for the whole list, capped at #{@recent_entries_limit} entries per
  KPI, so the list view can render latest values and inline trends cheaply.
  """
  def load_recent_entries(kpis, limit \\ @recent_entries_limit) when is_list(kpis) do
    recent = recent_entries_by_kpi_id(Enum.map(kpis, & &1.id), limit)

    Enum.map(kpis, fn kpi ->
      entries = Map.get(recent, kpi.id, [])
      %{kpi | entries: entries, latest_entry: List.last(entries)}
    end)
  end

  defp recent_entries_by_kpi_id([], _limit), do: %{}

  defp recent_entries_by_kpi_id(kpi_ids, limit) do
    ranked =
      from(e in KpiEntry,
        where: e.kpi_id in ^kpi_ids,
        select: %{
          id: e.id,
          rank: row_number() |> over(partition_by: e.kpi_id, order_by: [desc: e.period, desc: e.inserted_at, desc: e.id])
        }
      )

    from(e in KpiEntry,
      join: r in subquery(ranked),
      on: r.id == e.id,
      where: r.rank <= ^limit,
      order_by: [asc: e.kpi_id, asc: e.period, asc: e.inserted_at, asc: e.id]
    )
    |> Repo.all()
    |> Repo.preload(:recorded_by)
    |> Enum.group_by(& &1.kpi_id)
  end

  defdelegate create_kpi(creator, attrs), to: Operately.Operations.KpiCreation, as: :run
  defdelegate edit_kpi(author, kpi, attrs), to: Operately.Operations.KpiEditing, as: :run
  defdelegate delete_kpi(author, kpi), to: Operately.Operations.KpiDeleting, as: :run
  defdelegate log_entry(author, kpi, attrs), to: Operately.Operations.KpiEntryLogging, as: :run
  defdelegate edit_entry(author, kpi, entry, attrs), to: Operately.Operations.KpiEntryEditing, as: :run
  defdelegate delete_entry(author, kpi, entry), to: Operately.Operations.KpiEntryDeleting, as: :run
  defdelegate add_annotation(author, kpi, attrs), to: Operately.Operations.KpiAnnotationAdding, as: :run
  defdelegate edit_annotation(author, kpi, annotation, attrs), to: Operately.Operations.KpiAnnotationEditing, as: :run
  defdelegate delete_annotation(author, kpi, annotation), to: Operately.Operations.KpiAnnotationDeleting, as: :run
end
