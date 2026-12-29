defimpl OperatelyWeb.Api.Serializable, for: Operately.SecurityLimits do
  alias Operately.SecurityLimits

  def serialize(limits, level: :essential) do
    defaults = SecurityLimits.defaults()

    for {field, range} <- SecurityLimits.ranges(), into: %{version: limits.version} do
      rule = %{value: Map.fetch!(limits, field), default: Map.fetch!(defaults, field), minimum: range.first, maximum: range.last}
      {field, rule}
    end
  end
end
