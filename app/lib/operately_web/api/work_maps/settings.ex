defmodule OperatelyWeb.Api.WorkMaps.Settings do
  import Ecto.Changeset, only: [change: 2]
  import Ecto.Query

  alias Operately.Access.Filters
  alias Operately.Goals.Goal
  alias Operately.Projects.Project
  alias Operately.Repo
  alias Operately.WorkMaps.MapKpis
  alias Operately.WorkMaps.Settings, as: MapSettings
  alias OperatelyWeb.Api.WorkMaps.DefaultView

  @map_fields [:default_view, :pinned_kpi_ids]
  @max_pinned_kpis 3

  def read(scope, include_pins \\ true) do
    settings = Repo.get_by(MapSettings, owner_key(scope)) || %MapSettings{}

    %{
      default_view: DefaultView.for_read(settings.default_view, scope),
      # A space map also ranks the parent goals from other spaces that it shows as context.
      ordered_items: ordered_visible_items(%{scope | space_id: nil}, saved_order(scope, settings)),
      pinned_kpis: if(include_pins, do: MapKpis.pinned(scope, settings.pinned_kpi_ids), else: [])
    }
  end

  def read_pins(scope) do
    settings = Repo.get_by(MapSettings, owner_key(scope))
    ids = if settings, do: settings.pinned_kpi_ids, else: []

    pins = MapKpis.pinned(scope, ids)
    hidden = if length(pins) == length(ids), do: 0, else: length(MapKpis.existing_ids(scope, ids)) - length(pins)

    latest = MapKpis.latest_unpinned(scope, ids, @max_pinned_kpis - length(pins))
    %{pins: pins, latest: latest, pin_limit: @max_pinned_kpis - hidden}
  end

  def save(%{can_edit: false}, _attrs, _apply_moves), do: {:error, :forbidden}

  def save(scope, attrs, apply_moves) do
    Repo.transaction(fn ->
      if Map.take(attrs, [:ordered_item_ids | @map_fields]) == %{} and attrs[:parent_changes] in [nil, []], do: Repo.rollback(:bad_request)

      # Saves lock the shared company order before a space's settings, never after, so they cannot deadlock.
      if ids = attrs[:ordered_item_ids], do: save_order(scope, ids)

      settings = lock_settings(owner_key(scope))
      changes = map_changes(scope, settings, attrs)

      case apply_moves.() do
        :ok -> settings |> change(changes) |> Repo.update!()
        {:error, reason} -> Repo.rollback(reason)
      end
    end)
  end

  defp owner_key(%{space_id: nil} = scope), do: company_key(scope)
  defp owner_key(%{space_id: id}), do: [space_id: id]

  defp company_key(scope), do: [company_id: scope.person.company_id]

  # Company and space maps share the company order. A space map shows and reorders only its own items.
  defp saved_order(%{space_id: nil}, settings), do: settings.ordered_item_ids
  defp saved_order(scope, _settings), do: Repo.one(from s in MapSettings, where: ^company_key(scope), select: s.ordered_item_ids) || []

  defp save_order(scope, ids) do
    settings = lock_settings(company_key(scope))
    settings |> change(ordered_item_ids: reorder_items(scope, settings.ordered_item_ids, ids)) |> Repo.update!()
  end

  defp lock_settings(key) do
    # Two editors can both be the first to save this map.
    Repo.insert!(struct!(MapSettings, key), on_conflict: :nothing)
    Repo.one!(from s in MapSettings, where: ^key, lock: "FOR UPDATE")
  end

  defp map_changes(scope, settings, attrs) do
    attrs
    |> Map.take(@map_fields)
    |> Map.new(fn
      {:default_view, view} -> {:default_view, DefaultView.for_save(view, scope)}
      {:pinned_kpi_ids, ids} -> {:pinned_kpi_ids, reorder_pins(scope, settings.pinned_kpi_ids, ids)}
    end)
  end

  defp reorder_items(scope, saved_ids, requested_ids) do
    visible_items = visible_items_by_id(scope, Enum.uniq(saved_ids ++ requested_ids))
    merge_visible_order(saved_ids, requested_ids, Map.keys(visible_items))
  end

  defp reorder_pins(scope, saved_ids, requested_ids) do
    existing_ids = MapKpis.existing_ids(scope, saved_ids)
    visible_ids = MapKpis.visible_ids(scope, Enum.uniq(existing_ids ++ requested_ids))
    pins = merge_visible_order(existing_ids, requested_ids, visible_ids)

    if length(pins) > @max_pinned_kpis, do: Repo.rollback(:bad_request)
    pins
  end

  defp merge_visible_order(saved_ids, requested_ids, visible_ids) do
    visible = MapSet.new(visible_ids)
    requested = MapSet.new(requested_ids)

    if MapSet.size(requested) != length(requested_ids) or not MapSet.subset?(requested, visible) do
      Repo.rollback(:bad_request)
    end

    fill_visible_slots(saved_ids, requested_ids, visible)
  end

  # With B hidden, reordering [A, B, C] to [C, A, D] produces [C, B, A, D].
  defp fill_visible_slots([], remaining, _visible), do: remaining
  defp fill_visible_slots(saved, [], visible), do: Enum.reject(saved, &MapSet.member?(visible, &1))

  defp fill_visible_slots([id | saved], [next | rest] = requested, visible) do
    if MapSet.member?(visible, id) do
      [next | fill_visible_slots(saved, rest, visible)]
    else
      [id | fill_visible_slots(saved, requested, visible)]
    end
  end

  defp ordered_visible_items(scope, ids) do
    items = visible_items_by_id(scope, ids)
    ids |> Enum.map(&Map.get(items, &1)) |> Enum.reject(&is_nil/1)
  end

  defp visible_items_by_id(_, []), do: %{}

  defp visible_items_by_id(scope, ids) do
    goals = visible_items(Goal, scope, ids)
    projects = visible_items(Project, scope, ids)
    Map.new(goals ++ projects, &{&1.id, &1})
  end

  defp visible_items(schema, scope, ids) do
    query =
      from item in schema,
        where: item.company_id == ^scope.person.company_id and item.id in ^ids,
        select: struct(item, [:id, :name])

    query = if scope.space_id, do: where(query, [item], item.group_id == ^scope.space_id), else: query

    query
    |> Filters.filter_by_view_access(scope.person.id)
    |> Repo.all()
  end
end
