defmodule Operately.AccountRestrictions.Event do
  def __api_typename__, do: "restriction_event"

  use Operately.Schema

  alias Operately.AccountRestrictions.Incident
  alias Operately.People.Account

  @signals [:high_volume, :distinct_failures, :admin_denied, :internal_network_blocked]

  schema "account_restriction_events" do
    belongs_to :account, Account
    belongs_to :incident, Incident
    belongs_to :actor, Account

    field :signal_id, :binary_id
    field :kind, Ecto.Enum, values: @signals ++ [:suspend, :confirm, :dismiss, :restore]
    field :count, :integer
    field :reason, :string
    field :occurred_at, :utc_datetime_usec
    field :action, Ecto.Enum, values: Incident.actions()
    field :expires_at, :utc_datetime_usec
  end

  def signals, do: @signals

  # Events store effective access. An in-flight denial can flag the account
  # while a separate rate limit is already in force.
  def admin_flag?(%__MODULE__{kind: :admin_denied, action: action}) when action in [:none, :throttled, :restricted], do: true
  def admin_flag?(_), do: false
end
