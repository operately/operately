defmodule OperatelyEE.AdminApi.Queries.GetAccountRestrictions do
  use TurboConnect.Query
  import Ecto.Query

  alias Operately.AccountRestrictions
  alias Operately.AccountRestrictions.Incident
  alias Operately.People.Account
  alias Operately.Repo
  alias OperatelyWeb.Api.Serializer

  inputs do
    field :account_id, :id, null: false
  end

  outputs do
    field :version, :integer
    field? :current_incident_id, :string, null: true
    field :incidents, list_of(:restriction_incident)
  end

  def call(_conn, inputs) do
    with {:ok, account} <- Account.get(:system, id: inputs.account_id) do
      {incidents, current_id} = history(account)

      {:ok,
       %{
         version: Enum.sum_by(incidents, &length(&1.events)),
         current_incident_id: current_id,
         incidents: Serializer.serialize(incidents)
       }}
    end
  end

  defp history(account) do
    # Read both in one statement so a concurrent review cannot change the current ID between reads.
    current = from i in AccountRestrictions.current_query(account), select: i.id

    query =
      from i in Incident,
        where: i.account_id == ^account.id,
        join: e in assoc(i, :events),
        left_join: a in assoc(e, :actor),
        order_by: [desc: i.opened_at, asc: i.id, asc: e.occurred_at, asc: e.id],
        preload: [events: {e, actor: a}],
        select: {i, i.id in subquery(current)}

    rows = Repo.all(query)
    current_id = Enum.find_value(rows, fn {incident, current?} -> current? && incident.id end)
    {Enum.map(rows, &elem(&1, 0)), current_id}
  end
end
