defmodule Operately.AccountRestrictions do
  @moduledoc """
  Records account-wide abuse decisions. Each incident owns its restriction, so
  dismissing one incident leaves independent decisions intact. The event log
  captures the effective account action after each decision.
  """

  import Ecto.Query

  alias Operately.AccountRestrictions.{AlertEmailWorker, Event, Incident}
  alias Operately.People.Account
  alias Operately.RateLimit
  alias Operately.Repo

  @blocking_actions [:suspended, :pending_review, :banned]
  @signals Event.signals()
  @durations [throttled: 300, restricted: 3_600, suspended: 86_400]

  @doc "Returns the strongest active restriction, or nil. Expiry needs no background job."
  def current(account, now \\ DateTime.utc_now()) do
    Repo.one(current_query(account, now))
  end

  def current_query(%Account{id: account_id}, now \\ DateTime.utc_now()) do
    active(account_id, now)
    |> limit(1)
  end

  def check_access(account) do
    now = DateTime.utc_now()
    access_result(current(account, now), now)
  end

  defp access_result(nil, _now), do: :ok
  defp access_result(%{action: action}, _now) when action in @blocking_actions, do: {:error, :forbidden}
  defp access_result(%{expires_at: deadline}, now), do: {:error, {:rate_limited, retry_after(deadline, now)}}

  @doc "Counts one authenticated request after check_access/1 or lock_access/1 succeeds."
  def count_request(account) do
    count_request(account, Application.fetch_env!(:operately, :account_rate_limit), nil)
  end

  defp count_request(account, config, released_signal) do
    case RateLimit.check_with_signal(:account_requests, config, account.id, released_signal) do
      :ok -> :ok
      {:exceeded, id} -> throttle(account, config, id)
    end
  end

  defp throttle(account, config, id) do
    # Each instance has its own signal ID. Remember every crossing on the active
    # incident so a restore releases all those windows without extending the deadline.
    result =
      with_account_lock(account, [], fn now, restriction ->
        record_signal(account, :high_volume, id, config.limit + 1, now, restriction)
      end)

    case result do
      {:ok, :duplicate} -> count_request(account, config, id)
      {:ok, restriction} -> access_result(restriction, DateTime.utc_now())
      {:error, :not_found} -> {:error, :forbidden}
    end
  end

  def count_admin_denial(account) do
    config = Application.fetch_env!(:operately, :admin_denial_limit)

    RateLimit.signal_once(:admin_denied, config, account.id, fn id ->
      record(account, :admin_denied, id, config.limit)
    end)
  end

  def count_internal_network_block(account) do
    count_internal_network_block(account, Application.fetch_env!(:operately, :internal_network_block_limit), nil)
  end

  defp count_internal_network_block(account, config, released_signal) do
    with {:exceeded, id} <- RateLimit.signal_at_limit(:internal_network_blocked, config, account.id, released_signal),
         {:ok, :duplicate} <- record(account, :internal_network_blocked, id, config.limit),
         :ok <- check_access(account) do
      count_internal_network_block(account, config, id)
    end
  end

  @doc "Counts a normalized API path after an authenticated request returns 400 or 404."
  def count_failed_path(account, path) do
    count_failed_path(account, path, Application.fetch_env!(:operately, :distinct_failure_limit), nil)
  end

  defp count_failed_path(account, path, config, released_signal) do
    with {:reached, id} <- RateLimit.check_distinct(:distinct_failures, config, account.id, path, released_signal),
         {:ok, :duplicate} <- record(account, :distinct_failures, id, config.limit),
         :ok <- check_access(account) do
      # A restore released the decision before this local window expired.
      count_failed_path(account, path, config, id)
    end
  end

  defp retry_after(deadline, now) do
    ceil(DateTime.diff(deadline, now, :microsecond) / 1_000_000)
  end

  # Lock the account before any credential rows so issuance and suspension
  # serialize in the same order. A stale sign-in cannot outlive a restore.
  def lock_access(%Account{} = account) do
    with {:ok, fresh} <- lock_access(account.id) do
      if fresh.credential_version == account.credential_version, do: {:ok, fresh}, else: {:error, :forbidden}
    end
  end

  def lock_access(nil), do: {:error, :forbidden}

  def lock_access(id) when is_binary(id) do
    case lock_account(id) do
      nil -> {:error, :forbidden}
      account -> with :ok <- check_access(account), do: {:ok, account}
    end
  end

  def with_access(account, fun) do
    Repo.transact(fn ->
      with {:ok, _} <- lock_access(account), do: fun.()
    end)
  end

  defp lock_account(id), do: Repo.one(from a in Account, where: a.id == ^id, lock: "FOR UPDATE")

  @doc "Returns all decisions an account-wide restore would release, strongest first."
  def restore_snapshot(%Account{id: account_id}, now \\ DateTime.utc_now()) do
    active(account_id, now)
    |> select([i], map(i, [:id, :action, :expires_at, :status]))
    |> Repo.all()
  end

  def restricted_account_ids_query do
    active(DateTime.utc_now())
    |> exclude(:order_by)
    |> select([i], i.account_id)
  end

  def current_actions do
    active(DateTime.utc_now())
    |> distinct([i], i.account_id)
    |> select([i], {i.account_id, i.action})
    |> Repo.all()
    |> Map.new()
  end

  defp active(account_id, now), do: where(active(now), [i], i.account_id == ^account_id)

  defp active(now) do
    from i in Incident,
      where: i.action != :none and is_nil(i.released_at),
      where: is_nil(i.expires_at) or i.expires_at > ^now,
      order_by: [desc: i.action, desc: i.expires_at, asc: i.id]
  end

  @doc """
  Records a threshold crossing and its aggregate count. Reuse the same signal
  UUID on retries, including after expiry or administrative release.
  """
  def record(%Account{} = account, kind, signal_id, count, opts \\ []) when kind in @signals and is_integer(count) and count > 0 do
    with_account_lock(account, opts, fn now, _restriction ->
      id =
        case Ecto.UUID.cast(signal_id) do
          {:ok, id} -> id
          :error -> Repo.rollback(:invalid_signal_id)
        end

      record_signal(account, kind, id, count, now)
    end)
  end

  defp record_signal(account, kind, id, count, now, active_restriction \\ nil) do
    if Repo.exists?(from e in Event, where: e.account_id == ^account.id and e.signal_id == ^id) do
      active_restriction || :duplicate
    else
      incident = active_restriction || automatic_incident(account, now)
      unless active_restriction, do: escalate(incident, signal_action(incident, kind), now)
      log_event(account, incident, now, %Event{kind: kind, signal_id: id, count: count})
    end
  end

  @doc """
  Supports `:suspend`, `{:restore, snapshot}`, `{:confirm, incident_id}` and
  `{:dismiss, incident_id}`. Pass the result of `restore_snapshot/2` that the
  administrator reviewed so a newer decision cannot be released by mistake.
  """
  def review(%Account{} = account, command, %Account{} = actor, reason, opts \\ []) do
    with_account_lock(account, opts, fn now, _restriction ->
      unless Repo.exists?(from a in Account, where: a.id == ^actor.id and a.site_admin), do: Repo.rollback(:forbidden)
      unless is_binary(reason) and String.trim(reason) != "", do: Repo.rollback(:reason_required)

      # Events are append-only. Reject a stale review under the same lock as the
      # decision, e.g. if another confirmation would now turn this one into a ban.
      if version = opts[:expected_version] do
        actual = Repo.aggregate(from(e in Event, where: e.account_id == ^account.id), :count)
        if actual != version, do: Repo.rollback(:restriction_changed)
      end

      {kind, incident} = apply_review(account, command, now)
      log_event(account, incident, now, %Event{kind: kind, actor_id: actor.id, reason: String.trim(reason)})
    end)
  end

  # Lock the account even on its first signal, when no incident exists to lock.
  defp with_account_lock(account, opts, fun) do
    result =
      Repo.transaction(fn ->
        target = lock_account(account.id) || Repo.rollback(:not_found)
        now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)
        restriction = current(target, now)
        was_blocked = match?(%Incident{action: action} when action in @blocking_actions, restriction)
        event = fun.(now, restriction)

        disconnect? = not was_blocked and match?(%Event{action: action} when action in @blocking_actions, event)
        if disconnect?, do: {:ok, _} = Operately.People.Credentials.revoke(target)

        {event, alert?(event, restriction), disconnect?}
      end)

    case result do
      {:ok, {event, alert?, disconnect?}} ->
        if disconnect?, do: OperatelyWeb.ApiSocket.disconnect(account)
        if alert?, do: AlertEmailWorker.enqueue(event)
        {:ok, event}

      other ->
        other
    end
  end

  defp alert?(%Event{kind: kind}, _) when kind in [:restore, :dismiss], do: false

  defp alert?(%Event{} = event, previous) do
    cond do
      Event.admin_flag?(event) ->
        # Decide under the account lock. Two instances can record the same
        # flag with different signal IDs and out-of-order timestamps.
        not Repo.exists?(from e in Event, where: e.incident_id == ^event.incident_id and e.kind == :admin_denied and e.id != ^event.id)

      is_nil(previous) ->
        event.action in @blocking_actions

      true ->
        Incident.severity(event.action) > Incident.severity(previous.action)
    end
  end

  defp alert?(_, _), do: false

  defp automatic_incident(account, now) do
    window_start = DateTime.add(now, -3600, :second)

    query =
      from i in Incident,
        where: i.account_id == ^account.id and i.source == :automatic and i.status == :open,
        where: i.opened_at > ^window_start and is_nil(i.released_at),
        order_by: [desc: i.opened_at],
        limit: 1

    Repo.one(query) || Repo.insert!(%Incident{account_id: account.id, source: :automatic, opened_at: now})
  end

  defp signal_action(_incident, :high_volume), do: :throttled

  defp signal_action(incident, kind) do
    other_signals = @signals -- [:high_volume, kind]
    independent = from e in Event, where: e.incident_id == ^incident.id and e.kind in ^other_signals

    if Repo.exists?(independent) do
      :pending_review
    else
      case kind do
        :distinct_failures -> :restricted
        :internal_network_blocked -> :suspended
        :admin_denied -> :none
      end
    end
  end

  # Only a stronger action can replace an active restriction and reset its deadline.
  # Once it expires, even a weaker action can start a new restriction.
  defp escalate(_incident, :none, _now), do: :ok

  defp escalate(incident, action, now) do
    expired = incident.expires_at && DateTime.compare(incident.expires_at, now) != :gt

    if expired || Incident.severity(action) > Incident.severity(incident.action) do
      expires_at = if seconds = @durations[action], do: DateTime.add(now, seconds, :second)
      incident |> Ecto.Changeset.change(action: action, expires_at: expires_at) |> Repo.update!()
    end
  end

  defp apply_review(account, :suspend, now) do
    if match?(%Incident{action: action} when action in [:pending_review, :banned], current(account, now)) do
      Repo.rollback(:already_suspended)
    end

    incident = Repo.insert!(%Incident{account_id: account.id, source: :manual, opened_at: now, action: :pending_review})
    {:suspend, incident}
  end

  defp apply_review(account, {:restore, expected}, now) do
    snapshot = restore_snapshot(account, now)
    if snapshot == [], do: Repo.rollback(:not_restricted)
    if snapshot != expected, do: Repo.rollback(:restriction_changed)

    ids = Enum.map(snapshot, & &1.id)
    Repo.update_all(from(i in Incident, where: i.id in ^ids), set: [released_at: now])
    {:restore, hd(snapshot)}
  end

  defp apply_review(account, {kind, id}, now) when kind in [:confirm, :dismiss] do
    incident = Repo.get_by(Incident, id: id, account_id: account.id) || Repo.rollback(:not_found)
    if incident.status != :open, do: Repo.rollback(:already_reviewed)
    if kind == :confirm and incident.source == :manual, do: Repo.rollback(:manual_suspension)

    changes =
      case kind do
        :dismiss -> [status: :dismissed, released_at: now]
        :confirm -> confirmation(account)
      end

    {kind, incident |> Ecto.Changeset.change(changes) |> Repo.update!()}
  end

  defp confirmation(account) do
    if Repo.exists?(from i in Incident, where: i.account_id == ^account.id and i.status == :confirmed) do
      [status: :confirmed, action: :banned, expires_at: nil, released_at: nil]
    else
      [status: :confirmed]
    end
  end

  defp log_event(account, incident, now, event) do
    restriction = current(account, now)

    Repo.insert!(%{
      event
      | account_id: account.id,
        incident_id: incident.id,
        occurred_at: now,
        action: if(restriction, do: restriction.action, else: :none),
        expires_at: restriction && restriction.expires_at
    })
  end
end
