defimpl OperatelyWeb.Api.Serializable, for: Operately.Kpis.CompanyIndex.Row do
  alias Operately.WorkMaps.WorkMapKpi
  alias OperatelyWeb.Api.Serializer
  alias OperatelyWeb.Paths

  def serialize(row, _) do
    %{
      kpi: Serializer.serialize(WorkMapKpi.from_kpi(row.kpi)),
      champion: Serializer.serialize(row.kpi.champion),
      active_goals: Enum.map(row.active_goals, fn goal -> %{id: Paths.goal_id(goal), name: goal.name} end),
      pinned: row.pinned
    }
  end
end
