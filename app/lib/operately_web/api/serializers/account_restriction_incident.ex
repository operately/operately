defimpl OperatelyWeb.Api.Serializable, for: Operately.AccountRestrictions.Incident do
  alias OperatelyWeb.Api.Serializer

  def serialize(incident, level: :essential) do
    %{
      id: incident.id,
      status: incident.status,
      action: incident.action,
      manual: incident.source == :manual,
      opened_at: incident.opened_at,
      expires_at: incident.expires_at,
      released_at: incident.released_at,
      events: Serializer.serialize(incident.events)
    }
  end
end
