defmodule Operately.AccountRestrictions do
  @moduledoc """
  Records account-wide abuse decisions. Each incident owns its restriction, so
  dismissing one incident leaves independent decisions intact. The event log
  captures the effective account action after each decision.
  """

  import Ecto.Query

  alias Operately.AccountRestrictions.{Event, Incident}
  alias Operately.People.Account
  alias Operately.Repo

  @signals Event.signals()
  @durations [throttled: 300, restricted: 3_600, suspended: 86_400]

  @doc "Returns the strongest active restriction, or nil. Expiry needs no background job."
  def current(%Account{id: account_id}, now \\ DateTime.utc_now()) do
    active(account_id, now)
    |> order_by([i], desc: i.action, desc: i.expires_at)
    |> limit(1)
    |> Repo.one()
  end

  defp active(account_id, now) do
    from i in Incident,
      where: i.account_id == ^account_id and i.action != :none and is_nil(i.released_at),
      where: is_nil(i.expires_at) or i.expires_at > ^now
  end

  @doc """
  Records a threshold crossing and its aggregate count. Reuse the same signal
  UUID on retries, including after expiry or administrative release.
  """
  def record(%Account{} = account, kind, signal_id, count, opts \\ []) when kind in @signals and is_integer(count) and count > 0 do
    with_account_lock(account, opts, fn now ->
      id =
        case Ecto.UUID.cast(signal_id) do
          {:ok, id} -> id
          :error -> Repo.rollback(:invalid_signal_id)
        end

      if Repo.exists?(from e in Event, where: e.account_id == ^account.id and e.signal_id == ^id) do
        :duplicate
      else
        incident = automatic_incident(account, now)
        escalate(account, incident, signal_action(incident, kind), now)
        log_event(account, incident, now, %Event{kind: kind, signal_id: id, count: count})
      end
    end)
  end

  @doc """
  Supports `:suspend`, `{:restore, current_restriction}`, `{:confirm, incident_id}`
  and `{:dismiss, incident_id}`. Pass the restriction the administrator saw
  when requesting a restore so a newer decision cannot be released by mistake.
  """
  def review(%Account{} = account, command, %Account{} = actor, reason, opts \\ []) do
    with_account_lock(account, opts, fn now ->
      unless Repo.exists?(from a in Account, where: a.id == ^actor.id and a.site_admin), do: Repo.rollback(:forbidden)
      unless is_binary(reason) and String.trim(reason) != "", do: Repo.rollback(:reason_required)

      {kind, incident} = apply_review(account, command, now)
      log_event(account, incident, now, %Event{kind: kind, actor_id: actor.id, reason: String.trim(reason)})
    end)
  end

  # Lock the account even on its first signal, when no incident exists to lock.
  defp with_account_lock(account, opts, fun) do
    Repo.transaction(fn ->
      target = Repo.one(from a in Account, where: a.id == ^account.id, select: a.id, lock: "FOR UPDATE")
      if is_nil(target), do: Repo.rollback(:not_found)
      fun.(Keyword.get_lazy(opts, :now, &DateTime.utc_now/0))
    end)
  end

  defp automatic_incident(account, now) do
    window_start = DateTime.add(now, -3600, :second)

    query =
      from i in Incident,
        where: i.account_id == ^account.id and i.source == :automatic,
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

  defp escalate(account, incident, action, now) do
    existing = current(account, now)

    if is_nil(existing) or Incident.severity(action) > Incident.severity(existing.action) do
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

  defp apply_review(account, {:restore, %Incident{} = expected}, now) do
    incident = current(account, now) || Repo.rollback(:not_restricted)
    fields = [:id, :action, :expires_at, :status]

    if Map.take(incident, fields) != Map.take(expected, fields), do: Repo.rollback(:restriction_changed)

    Repo.update_all(active(account.id, now), set: [released_at: now])
    {:restore, incident}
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
