defmodule Operately.AccountRestrictions.Incident do
  def __api_typename__, do: "restriction_incident"

  use Operately.Schema

  # Larger stored values take precedence when several incidents are active.
  @actions [none: 0, throttled: 1, restricted: 2, suspended: 3, pending_review: 4, banned: 5]

  schema "account_restriction_incidents" do
    belongs_to :account, Operately.People.Account

    has_many :events, Operately.AccountRestrictions.Event

    field :source, Ecto.Enum, values: [:automatic, :manual]
    field :status, Ecto.Enum, values: [:open, :confirmed, :dismissed], default: :open
    field :action, Ecto.Enum, values: @actions, default: :none
    field :opened_at, :utc_datetime_usec
    field :expires_at, :utc_datetime_usec
    field :released_at, :utc_datetime_usec
  end

  def actions, do: @actions
  def severity(action), do: Keyword.fetch!(@actions, action)
end
