defmodule OperatelyWeb.DevChecks do
  @moduledoc """
  Reuse successful Phoenix development checks across requests between edits.
  Only the checks are skipped. Responses and request data are never cached.
  """
  # A failed recompile can leave this module unavailable. Restarting it would
  # bring down the application supervisor. Fall back to per-request checks.
  use GenServer, restart: :temporary

  # Bound staleness if Docker misses an event or the database changes independently.
  @max_age_ms 5_000

  def start_link(subscribe) do
    GenServer.start_link(__MODULE__, subscribe, name: __MODULE__)
  end

  def run(conn, checks) do
    case current_status() do
      :clean -> conn
      :unavailable -> checks.(conn)
      {:check, ref} -> run_checks(conn, checks, ref)
    end
  end

  defp current_status do
    # Compiling can take longer than GenServer's default timeout.
    case GenServer.call(__MODULE__, :status, :infinity) do
      :retry -> current_status()
      status -> status
    end
  catch
    :exit, _ -> :unavailable
  end

  # Run the plugs in the request process so errors go to the right connection.
  defp run_checks(conn, checks, ref) do
    conn = checks.(conn)
    status = if conn.halted, do: :unavailable, else: :clean
    GenServer.cast(__MODULE__, {:finished, ref, status})
    conn
  catch
    kind, reason ->
      GenServer.cast(__MODULE__, {:finished, ref, :unavailable})
      :erlang.raise(kind, reason, __STACKTRACE__)
  end

  @impl true
  def init(subscribe) do
    case subscribe.() do
      nil ->
        :ignore

      pid ->
        Process.monitor(pid)
        {:ok, %{checked_at: nil, checking: nil, waiting: []}}
    end
  catch
    # The file monitor can disappear between lookup and subscription.
    :exit, _ -> :ignore
  end

  @impl true
  def handle_call(:status, from, %{checking: ref} = state) when is_reference(ref) do
    {:noreply, %{state | waiting: [from | state.waiting]}}
  end

  def handle_call(:status, {pid, _}, state) do
    if state.checked_at && System.monotonic_time(:millisecond) - state.checked_at < @max_age_ms do
      {:reply, :clean, state}
    else
      ref = Process.monitor(pid)
      {:reply, {:check, ref}, %{state | checking: ref}}
    end
  end

  @impl true
  def handle_cast({:finished, ref, status}, %{checking: ref} = state) do
    {:noreply, finish(state, status)}
  end

  # An edit invalidated the check while it was running.
  def handle_cast({:finished, _, _}, state), do: {:noreply, state}

  @impl true
  def handle_info({:DOWN, ref, :process, _, _}, %{checking: ref} = state), do: {:noreply, finish(state, :retry)}
  def handle_info({:DOWN, _, :process, _, _}, state), do: {:stop, :normal, state}
  def handle_info({:file_event, _, :stop}, state), do: {:stop, :normal, state}
  def handle_info({:file_event, _, {_path, _events}}, state), do: {:noreply, finish(state, :retry)}

  defp finish(state, status) do
    if state.checking, do: Process.demonitor(state.checking, [:flush])
    Enum.each(state.waiting, &GenServer.reply(&1, status))
    checked_at = if status == :clean, do: System.monotonic_time(:millisecond)
    %{state | checking: nil, waiting: [], checked_at: checked_at}
  end
end
