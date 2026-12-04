defimpl OperatelyWeb.Api.Serializable, for: Operately.Goals.Target do
  def serialize(target, level: :essential) do
    %{
      id: OperatelyWeb.Paths.target_id(target.id),
      kpi_id: target.kpi_id && OperatelyWeb.Paths.kpi_id(target.kpi_id),
      kpi_name: target.kpi_name,
      kpi_space_id: target.kpi_space_id && OperatelyWeb.Paths.space_id(target.kpi_space_id),
      reading_period: OperatelyWeb.Api.Serializer.serialize(target.reading_period),
      baseline_period: OperatelyWeb.Api.Serializer.serialize(target.baseline_period),
      name: target.name,
      from: target.from,
      to: target.to,
      unit: target.unit,
      index: target.index,
      value: target.value,
      inserted_at: OperatelyWeb.Api.Serializer.serialize(target.inserted_at),
      updated_at: OperatelyWeb.Api.Serializer.serialize(target.updated_at)
    }
  end
end
