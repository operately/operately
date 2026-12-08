defimpl OperatelyWeb.Api.Serializable, for: Operately.Goals.Update do
  alias Operately.Goals.CheckInTargets

  def serialize(update, level: :essential) do
    %{
      id: OperatelyWeb.Paths.goal_update_id(update),
      status: Atom.to_string(update.status),
      state: Atom.to_string(update.state),
      message: Jason.encode!(update.message),
      inserted_at: OperatelyWeb.Api.Serializer.serialize(update.inserted_at),
      updated_at: OperatelyWeb.Api.Serializer.serialize(update.updated_at),
      published_at: OperatelyWeb.Api.Serializer.serialize(update.published_at),
      scheduled_at: OperatelyWeb.Api.Serializer.serialize(update.scheduled_at),
      goal_target_updates: serialize_targets(update),
      checklist: serialize_checks(update.checks),
      timeframe: OperatelyWeb.Api.Serializer.serialize(Operately.Goals.Update.timeframe(update)),
      acknowledged: !!update.acknowledged_at,
      acknowledged_at: OperatelyWeb.Api.Serializer.serialize(update.acknowledged_at)
    }
  end

  def serialize(update, level: :full) do
    serialize(update, level: :essential)
    |> Map.merge(%{
      goal: OperatelyWeb.Api.Serializer.serialize(update.goal),
      author: OperatelyWeb.Api.Serializer.serialize(update.author),
      acknowledging_person: OperatelyWeb.Api.Serializer.serialize(update.acknowledged_by),
      reactions: OperatelyWeb.Api.Serializer.serialize(update.reactions),
      comments_count: update.comment_count || 0,
      subscription_list: OperatelyWeb.Api.Serializer.serialize(update.subscription_list),
      potential_subscribers: OperatelyWeb.Api.Serializer.serialize(update.potential_subscribers),
      notifications: OperatelyWeb.Api.Serializer.serialize(update.notifications),
      permissions: update.permissions && OperatelyWeb.Api.Serializer.serialize(update.permissions)
    })
  end

  defp serialize_targets(update) do
    Enum.map(CheckInTargets.visible_targets(update), fn target ->
      fields = Map.from_struct(target) |> Map.drop([:kpi_id, :baseline_period])

      if CheckInTargets.measured?(target) do
        source = Map.fetch!(update.visible_kpis, target.kpi_id)

        Map.merge(fields, %{
          baseline_period: Date.to_iso8601(target.baseline_period),
          kpi_id: OperatelyWeb.Paths.kpi_id(source.id),
          kpi_space_id: OperatelyWeb.Paths.space_id(source.space_id),
          kpi_name: source.name
        })
      else
        fields
      end
    end)
  end

  defp serialize_checks(nil), do: []
  defp serialize_checks(checks), do: Enum.map(checks, &Map.from_struct(&1))
end
