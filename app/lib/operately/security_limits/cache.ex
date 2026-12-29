defmodule Operately.SecurityLimits.Cache do
  @moduledoc "Keeps a single in-memory snapshot per instance. Only this process replaces it."

  use GenServer
  require Logger

  alias Operately.SecurityLimits
  alias OperatelyWeb.Endpoint

  @topic "security_limits"

  def start_link(opts), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)

  def get, do: :persistent_term.get(__MODULE__)

  def refresh, do: GenServer.call(__MODULE__, :refresh)

  def changed(saved) do
    GenServer.call(__MODULE__, {:saved, saved})
    Endpoint.broadcast(@topic, "changed", %{version: saved.version})
  rescue
    error -> Logger.warning("Could not broadcast security limits change: #{Exception.message(error)}")
  catch
    :exit, reason -> Logger.warning("Could not refresh security limits: #{inspect(reason)}")
  end

  @impl true
  def init(_opts) do
    :ok = Phoenix.PubSub.subscribe(Operately.PubSub, @topic)
    :persistent_term.put(__MODULE__, SecurityLimits.get!())
    interval = Application.get_env(:operately, :security_limits_refresh_interval, :timer.minutes(1))
    schedule_refresh(interval)
    {:ok, interval}
  end

  @impl true
  def handle_call(:refresh, _from, interval) do
    {:reply, reload(), interval}
  end

  def handle_call({:saved, saved}, _from, interval) do
    # Concurrent saves can reach this process out of commit order.
    if saved.version > get().version, do: :persistent_term.put(__MODULE__, saved)
    {:reply, :ok, interval}
  end

  @impl true
  def handle_info(%Phoenix.Socket.Broadcast{topic: @topic, event: "changed", payload: payload}, interval) do
    if payload[:version] != get().version, do: reload()
    {:noreply, interval}
  end

  def handle_info(:refresh, interval) do
    reload()
    schedule_refresh(interval)
    {:noreply, interval}
  end

  defp schedule_refresh(:infinity), do: :ok
  defp schedule_refresh(interval), do: Process.send_after(self(), :refresh, interval)

  defp reload do
    limits = SecurityLimits.get!()
    if limits != get(), do: :persistent_term.put(__MODULE__, limits)
    :ok
  rescue
    error ->
      Logger.warning("Keeping previous security limits after refresh failed: #{Exception.message(error)}")
      :error
  end
end
