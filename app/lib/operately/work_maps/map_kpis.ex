defmodule Operately.WorkMaps.MapKpis do
  import Ecto.Query
  alias Operately.Kpis
  alias Operately.Repo

  @page_size 50

  def latest_unpinned(_scope, _pinned_ids, 0), do: []

  def latest_unpinned(scope, pinned_ids, limit) do
    visible(scope)
    |> where([k], k.id not in ^pinned_ids)
    |> order_by([k], desc: k.inserted_at, desc: k.id)
    |> limit(^limit)
    |> preload([space: s], space: s)
    |> Repo.all()
    |> Kpis.load_recent_entries()
  end

  def search(scope, search, offset) do
    rows =
      visible(scope)
      |> where([k], fragment("strpos(lower(?), lower(?)) > 0", k.name, ^search))
      |> order_by([k], [k.name, k.id])
      |> offset(^offset)
      |> limit(^(@page_size + 1))
      |> preload([space: s], space: s)
      |> Repo.all()

    {Kpis.load_recent_entries(Enum.take(rows, @page_size), 1), length(rows) > @page_size}
  end

  def pinned(_, []), do: []

  def pinned(scope, ids) do
    kpis =
      visible(scope)
      |> where([k], k.id in ^ids)
      |> preload([space: s], space: s)
      |> Repo.all()
      |> Kpis.load_recent_entries()
      |> Map.new(&{&1.id, &1})

    for id <- ids, kpi = kpis[id], do: kpi
  end

  def visible_ids(scope, ids), do: visible(scope) |> where([k], k.id in ^ids) |> select([k], k.id) |> Repo.all()

  def existing_ids(scope, ids) do
    existing = Kpis.in_company(scope.person.company_id, scope.space_id) |> where([k], k.id in ^ids) |> select([k], k.id) |> Repo.all() |> MapSet.new()
    Enum.filter(ids, &MapSet.member?(existing, &1))
  end

  defp visible(scope), do: Kpis.visible_in_company(scope.person, scope.space_id)
end
