defimpl OperatelyWeb.Api.Serializable, for: Operately.AccountRestrictions.Event do
  def serialize(event, level: :essential) do
    %{
      id: event.id,
      kind: event.kind,
      occurred_at: event.occurred_at,
      action: event.action,
      expires_at: event.expires_at,
      count: event.count,
      actor_email: event.actor && event.actor.email,
      reason: event.reason
    }
  end
end
