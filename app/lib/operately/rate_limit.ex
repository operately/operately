defmodule Operately.RateLimit do
  @moduledoc """
  Per-instance fixed-window rate limiting. The supervised process owns the ETS
  table and checks all counters for a request before incrementing any of them.
  """

  use GenServer

  @table :operately_rate_limit
  @prune_interval_ms :timer.minutes(5)

  def start_link(_opts \\ []) do
    GenServer.start_link(__MODULE__, %{}, name: __MODULE__)
  end

  @impl GenServer
  def init(_opts) do
    :ets.new(@table, [:named_table, :protected, read_concurrency: true])
    schedule_prune()

    {:ok, %{}}
  end

  @doc """
  Checks each configured key independently for a rule. Missing or blank values
  are skipped. Returns `:ok` or `{:error, retry_after_seconds}`.
  """
  def check(rule, %{keys: keys, limit: limit, period_seconds: period_seconds}, values) do
    buckets =
      for key <- keys,
          value = Keyword.get(values, key),
          is_binary(value) and String.trim(value) != "",
          uniq: true,
          do: {rule, key, value}

    case buckets do
      [] -> :ok
      _ -> GenServer.call(__MODULE__, {:check, buckets, limit, period_seconds})
    end
  end

  @doc """
  Formats `conn.remote_ip` (or any `:inet.ip_address()`) for use as a rate-limit key.
  """
  def format_ip(nil), do: nil

  def format_ip(ip) when is_tuple(ip) do
    ip
    |> :inet.ntoa()
    |> to_string()
  end

  @doc """
  Keep the signal UUID and observed count stable across retries. A live limit
  change can put an existing counter above the new threshold. Pass the released
  signal to start fresh after a restore without clearing a newer window.
  """
  def check_with_signal(rule, %{limit: limit, period_seconds: period}, subject, released_signal \\ nil) do
    GenServer.call(__MODULE__, {:check_with_signal, {rule, subject}, limit + 1, period, released_signal})
  end

  @doc "Returns a stable signal starting on the Nth occurrence, until the window expires or the signal is released."
  def signal_at_limit(rule, %{limit: limit, period_seconds: period}, subject, released_signal) do
    GenServer.call(__MODULE__, {:check_with_signal, {rule, subject}, limit, period, released_signal})
  end

  @doc """
  Records a signal on the Nth occurrence without blocking later requests.
  Concurrent callers can get the same ID until persistence succeeds, so the
  callback must be idempotent. It runs in the caller, outside the limiter.
  """
  def signal_once(rule, config, subject, record) do
    with {:exceeded, id, count} <- signal_at_limit(rule, config, subject, nil),
         {:ok, _} = result <- record.(id, count) do
      GenServer.cast(__MODULE__, {:recorded, {rule, subject}, id})
      result
    end
  end

  @doc """
  Returns a stable signal on the Nth distinct value in a fixed window.
  Only fixed-size digests are retained, and the signal replaces the full set.
  """
  def check_distinct(rule, %{limit: limit, period_seconds: period}, subject, value, released_signal \\ nil) do
    digest = :crypto.hash(:sha256, value)
    GenServer.call(__MODULE__, {:distinct, {rule, subject}, limit, period, digest, released_signal})
  end

  def clear do
    GenServer.call(__MODULE__, :clear)
  end

  @impl GenServer
  def handle_call({:check, bucket_keys, limit, period_seconds}, _from, state) do
    now = now()

    result =
      case rejected_bucket(bucket_keys, limit, period_seconds, now) do
        {:error, _retry_after} = error ->
          error

        :ok ->
          increment_buckets(bucket_keys, period_seconds, now)
          :ok
      end

    {:reply, result, state}
  end

  def handle_call({:check_with_signal, bucket, threshold, period, released_signal}, _from, state) do
    now = now()

    result =
      case current_bucket(bucket, period, now) do
        {:current, _, :recorded} ->
          :ok

        {:current, _, {:exceeded, id, _} = signal} when id != released_signal ->
          signal

        {:current, start, count} when is_integer(count) ->
          count_for_signal(bucket, start, period, threshold, count + 1)

        _ ->
          count_for_signal(bucket, now, period, threshold, 1)
      end

    {:reply, result, state}
  end

  def handle_call({:distinct, bucket, limit, period, digest, released_signal}, _from, state) do
    now = now()

    result =
      case current_bucket(bucket, period, now) do
        {:current, _, {:reached, id, _} = signal} when id != released_signal ->
          signal

        {:current, start, %MapSet{} = values} ->
          add_distinct(bucket, start, period, limit, values, digest)

        _ ->
          add_distinct(bucket, now, period, limit, MapSet.new(), digest)
      end

    {:reply, result, state}
  end

  def handle_call(:clear, _from, state) do
    :ets.delete_all_objects(@table)

    {:reply, :ok, state}
  end

  @impl GenServer
  def handle_cast({:recorded, bucket, id}, state) do
    # A delayed acknowledgement must not silence a newer window.
    case :ets.lookup(@table, bucket) do
      [{^bucket, _, {:exceeded, ^id, _}, _}] -> :ets.update_element(@table, bucket, {3, :recorded})
      _ -> :ok
    end

    {:noreply, state}
  end

  @impl GenServer
  def handle_info(:prune_expired, state) do
    prune_expired()
    schedule_prune()

    {:noreply, state}
  end

  defp count_for_signal(bucket, start, period, threshold, count) do
    if count >= threshold do
      signal = {:exceeded, Ecto.UUID.generate(), count}
      insert_bucket(bucket, start, signal, period)
      signal
    else
      insert_bucket(bucket, start, count, period)
      :ok
    end
  end

  defp add_distinct(bucket, start, period, limit, values, digest) do
    values = MapSet.put(values, digest)

    count = MapSet.size(values)

    if count >= limit do
      signal = {:reached, Ecto.UUID.generate(), count}
      insert_bucket(bucket, start, signal, period)
      signal
    else
      insert_bucket(bucket, start, values, period)
      :ok
    end
  end

  defp rejected_bucket(bucket_keys, limit, period_seconds, now) do
    Enum.reduce_while(bucket_keys, :ok, fn bucket_key, _acc ->
      case current_bucket(bucket_key, period_seconds, now) do
        {:current, window_start, count} when count >= limit ->
          {:halt, {:error, retry_after(window_start, period_seconds, now)}}

        _ ->
          {:cont, :ok}
      end
    end)
  end

  defp increment_buckets(bucket_keys, period_seconds, now) do
    Enum.each(bucket_keys, fn bucket_key ->
      case current_bucket(bucket_key, period_seconds, now) do
        {:current, window_start, count} ->
          insert_bucket(bucket_key, window_start, count + 1, period_seconds)

        :expired_or_missing ->
          insert_bucket(bucket_key, now, 1, period_seconds)
      end
    end)
  end

  defp current_bucket(bucket_key, period_seconds, now) do
    case :ets.lookup(@table, bucket_key) do
      [{^bucket_key, window_start, count, _expires_at}] when now - window_start < period_seconds ->
        {:current, window_start, count}

      _ ->
        :expired_or_missing
    end
  end

  defp insert_bucket(bucket_key, window_start, count, period_seconds) do
    :ets.insert(@table, {bucket_key, window_start, count, window_start + period_seconds})
  end

  defp retry_after(window_start, period_seconds, now) do
    max(period_seconds - (now - window_start), 1)
  end

  defp prune_expired do
    now = now()

    :ets.select_delete(@table, [
      {{:"$1", :"$2", :"$3", :"$4"}, [{:<, :"$4", now}], [true]}
    ])
  end

  defp schedule_prune, do: Process.send_after(self(), :prune_expired, @prune_interval_ms)

  defp now, do: System.system_time(:second)
end
