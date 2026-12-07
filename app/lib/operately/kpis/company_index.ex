defmodule Operately.Kpis.CompanyIndex do
  import Ecto.Query

  alias Operately.Access.Filters
  alias Operately.Goals.Goal
  alias Operately.Kpis
  alias Operately.Repo
  alias Operately.WorkMaps.Settings

  defmodule Row do
    defstruct [:kpi, :active_goals, :pinned]

    def __api_typename__, do: "company_kpi_row"
  end

  def list(person, inputs) do
    goals = active_goal_links(person)
    pin_ids = Repo.one(from s in Settings, where: s.company_id == ^person.company_id, select: s.pinned_kpi_ids) || []

    matches =
      Kpis.visible_in_company(person, inputs[:space_id])
      |> search(String.trim(inputs[:query] || ""))
      |> filter_active_goals(goals, inputs[:has_active_goals])
      |> filter_goal(goals, inputs[:active_goal_id])

    counts =
      from(k in matches,
        select: %{total_count: count(k.id), space_count: count(k.space_id, :distinct), pinned_count: filter(count(k.id), k.id in ^pin_ids)}
      )
      |> Repo.one!()

    rows = if inputs.offset < counts.total_count, do: page_rows(matches, inputs, goals, pin_ids), else: []
    Map.put(counts, :kpis, rows)
  end

  defp page_rows(matches, inputs, goals, pin_ids) do
    kpis =
      from([k, space: s] in matches,
        order_by: [s.name, s.id, k.name, k.id],
        preload: [:champion, space: s],
        limit: ^inputs.limit,
        offset: ^inputs.offset
      )
      |> Repo.all()
      |> Kpis.load_recent_entries()

    links = goals_for_page(goals, kpis)
    Enum.map(kpis, &%Row{kpi: &1, active_goals: Map.get(links, &1.id, []), pinned: &1.id in pin_ids})
  end

  defp active_goal_links(person) do
    from(g in Goal, join: t in assoc(g, :targets), as: :target, where: g.company_id == ^person.company_id and is_nil(g.closed_at) and not is_nil(t.kpi_id))
    |> Filters.filter_by_view_access(person.id)
  end

  defp goals_for_page(_, []), do: %{}

  defp goals_for_page(goals, kpis) do
    ids = Enum.map(kpis, & &1.id)

    from([g, target: t] in goals,
      where: t.kpi_id in ^ids,
      distinct: true,
      order_by: [g.name, g.id],
      select: {t.kpi_id, %{id: g.id, name: g.name}}
    )
    |> Repo.all()
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
  end

  defp search(query, ""), do: query
  defp search(query, term), do: where(query, [k], fragment("strpos(lower(?), lower(?)) > 0", k.name, ^term))

  defp filter_active_goals(query, _, nil), do: query
  defp filter_active_goals(query, goals, true), do: where(query, [k], k.id in subquery(kpi_ids(goals)))
  defp filter_active_goals(query, goals, false), do: where(query, [k], k.id not in subquery(kpi_ids(goals)))

  defp filter_goal(query, _, nil), do: query

  defp filter_goal(query, goals, id) do
    links = where(goals, [g], g.id == ^id)
    where(query, [k], k.id in subquery(kpi_ids(links)))
  end

  defp kpi_ids(goals), do: select(goals, [target: t], t.kpi_id)
end
