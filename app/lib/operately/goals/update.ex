defmodule Operately.Goals.Update do
  def __api_typename__, do: "goal_progress_update"

  use Operately.Schema
  use Operately.Repo.Getter

  alias Operately.Notifications
  alias Operately.Goals.Update.Permissions
  alias Operately.ContextualDates.Timeframe

  @valid_statuses [:on_track, :caution, :off_track]
  @valid_states [:draft, :scheduled, :published]

  schema "goal_updates" do
    belongs_to :goal, Operately.Goals.Goal, foreign_key: :goal_id
    belongs_to :author, Operately.People.Person, foreign_key: :author_id
    belongs_to :subscription_list, Notifications.SubscriptionList, foreign_key: :subscription_list_id

    has_one :access_context, through: [:goal, :access_context]
    has_one :space, through: [:goal, :group]
    has_many :reactions, Operately.Updates.Reaction, foreign_key: :entity_id, where: [entity_type: :goal_update]
    has_many :comments, Operately.Updates.Comment, foreign_key: :entity_id, where: [entity_type: :goal_update]

    field :message, :map
    field :status, Ecto.Enum, values: @valid_statuses
    field :state, Ecto.Enum, values: @valid_states, default: :published
    field :published_at, :utc_datetime
    field :scheduled_at, :utc_datetime
    embeds_one :timeframe, Operately.ContextualDates.Timeframe, on_replace: :delete

    field :acknowledged_at, :utc_datetime
    belongs_to :acknowledged_by, Operately.People.Person, foreign_key: :acknowledged_by_id
    embeds_many :targets, Operately.Goals.Update.Target, on_replace: :delete
    embeds_many :checks, Operately.Goals.Update.Check, on_replace: :delete

    # populated with after load hooks
    field :visible_kpis, :map, virtual: true, default: %{}
    field :potential_subscribers, :any, virtual: true
    field :notifications, :any, virtual: true, default: []
    field :permissions, :any, virtual: true
    field :comment_count, :any, virtual: true

    timestamps()
    requester_access_level()
    request_info()
  end

  def changeset(attrs) do
    changeset(%__MODULE__{}, attrs)
  end

  def changeset(check_in, attrs) do
    check_in
    |> cast(attrs, [
      :goal_id,
      :author_id,
      :message,
      :status,
      :state,
      :published_at,
      :scheduled_at,
      :acknowledged_at,
      :acknowledged_by_id,
      :subscription_list_id
    ])
    |> cast_embed(:targets)
    |> cast_embed(:checks)
    |> cast_timeframe(attrs)
    |> Operately.StateMachine.cast_and_validate(:state, %{
      initial: :draft,
      states: [
        %{name: :draft, allow_transition_to: [:scheduled, :published]},
        %{name: :scheduled, allow_transition_to: [:draft, :published]},
        %{name: :published, allow_transition_to: [], on_enter: &publish/1}
      ]
    })
    |> validate_required([
      :goal_id,
      :author_id,
      :message,
      :status,
      :state,
      :subscription_list_id
    ])
    |> Operately.Blobs.Attachments.validate_tracking()
  end

  def valid_statuses, do: @valid_statuses
  def valid_states, do: @valid_states

  # An empty snapshot records an explicit clear; nil means the date was omitted.
  # Hide this storage distinction when displaying dates or recording activities.
  def timeframe(%__MODULE__{timeframe: %Timeframe{contextual_start_date: nil, contextual_end_date: nil, start_date: nil, end_date: nil}}), do: nil
  def timeframe(%__MODULE__{timeframe: timeframe}), do: timeframe

  defp cast_timeframe(changeset, %{timeframe: nil}), do: put_embed(changeset, :timeframe, %Timeframe{})
  defp cast_timeframe(changeset, %{"timeframe" => nil}), do: put_embed(changeset, :timeframe, %Timeframe{})
  defp cast_timeframe(changeset, _attrs), do: cast_embed(changeset, :timeframe)

  defp publish(changeset) do
    changeset
    |> put_change(:published_at, Operately.Time.utc_datetime_now())
    |> prepare_changes(&Operately.Goals.CheckInTargets.capture/1)
  end

  #
  # After load hooks
  #

  def set_potential_subscribers(update = %__MODULE__{}) do
    subs =
      if not is_nil(update.space) and Ecto.assoc_loaded?(update.space) and Ecto.assoc_loaded?(update.space.members) do
        update
        |> Notifications.SubscribersLoader.preload_subscriptions()
        |> Notifications.Subscriber.from_goal_update()
      else
        []
      end

    %{update | potential_subscribers: subs}
  end

  def preload_permissions(update, access_level \\ nil, user_id \\ nil, company_read_only \\ false)

  def preload_permissions(update, nil, nil, company_read_only) do
    preload_permissions(update, update.request_info.access_level, update.request_info.requester.id, company_read_only)
  end

  def preload_permissions(update, access_level, nil, company_read_only) do
    preload_permissions(update, access_level, update.request_info.requester.id, company_read_only)
  end

  def preload_permissions(update, access_level, user_id, company_read_only) do
    update = Repo.preload(update, :goal)

    permissions = Permissions.calculate(access_level, update, user_id, company_read_only: company_read_only)
    Map.put(update, :permissions, permissions)
  end

  def preload_comment_count(check_ins) when is_list(check_ins) do
    ids = Enum.map(check_ins, & &1.id)

    comment_counts =
      Repo.all(
        from c in Operately.Updates.Comment,
          where: c.entity_type == :goal_update and c.entity_id in ^ids,
          group_by: c.entity_id,
          select: {c.entity_id, count(c.id)}
      )

    comment_counts_map = Map.new(comment_counts)

    Enum.map(check_ins, fn check_in ->
      comment_count = Map.get(comment_counts_map, check_in.id, 0)
      Map.put(check_in, :comment_count, comment_count)
    end)
  end
end
