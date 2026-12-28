defmodule OperatelyWeb.DevChecksTest do
  use ExUnit.Case, async: false

  alias OperatelyWeb.DevChecks

  test "without a file monitor every request runs the checks" do
    assert check() == :checked
    assert check() == :checked
  end

  test "a monitor lost during subscription does not prevent startup" do
    assert DevChecks.start_link(fn -> exit({:noproc, {GenServer, :call, []}}) end) == :ignore
    assert check() == :checked
  end

  test "a crashing watcher falls back to per-request checks without restarting" do
    parent = self()

    subscribe = fn ->
      send(parent, :subscribed)
      parent
    end

    watcher = start_supervised!({DevChecks, subscribe})
    assert_receive :subscribed
    ref = Process.monitor(watcher)
    Process.exit(watcher, :kill)
    assert_receive {:DOWN, ^ref, :process, ^watcher, :killed}
    refute_receive :subscribed
    assert check() == :checked
    assert check() == :checked
  end

  test "concurrent requests wait for the first successful check" do
    start_watcher()
    first = blocking_request()
    second = Task.async(fn -> check() end)
    assert Task.yield(second, 50) == nil
    send(first.pid, :continue)
    assert Task.await(first) == :checked
    assert Task.await(second) == :skipped
  end

  test "requests can retry if the checking request dies" do
    start_watcher()
    first = blocking_request()
    second = Task.async(fn -> check() end)
    Task.shutdown(first, :brutal_kill)
    assert Task.await(second) == :checked
    assert check() == :skipped
  end

  test "checks expire even when no edit is reported" do
    watcher = start_watcher()
    assert check() == :checked
    :sys.replace_state(watcher, fn state -> %{state | checked_at: state.checked_at - 5_000} end)
    assert check() == :checked
  end

  test "a crashed file monitor restores per-request checks" do
    monitor = spawn(fn -> Process.sleep(:infinity) end)
    watcher = start_supervised!({DevChecks, fn -> monitor end})
    ref = Process.monitor(watcher)
    Process.exit(monitor, :kill)
    assert_receive {:DOWN, ^ref, :process, ^watcher, :normal}
    assert check() == :checked
    assert check() == :checked
  end

  test "successful checks are reused until the next source event" do
    watcher = start_watcher()
    assert check() == :checked
    assert check() == :skipped

    edit(watcher)
    assert check() == :checked
  end

  test "a stopped file monitor restores per-request checks" do
    watcher = start_watcher()
    ref = Process.monitor(watcher)
    send(watcher, {:file_event, self(), :stop})
    assert_receive {:DOWN, ^ref, :process, ^watcher, :normal}

    assert check() == :checked
    assert check() == :checked
  end

  test "a failed check or an edit during a check keeps the next request dirty" do
    watcher = start_watcher()
    assert check(fn conn -> Plug.Conn.halt(conn) end) == :checked

    assert check(fn conn ->
             edit(watcher)
             conn
           end) == :checked

    assert check() == :checked
  end

  defp start_watcher do
    monitor = self()
    start_supervised!({DevChecks, fn -> monitor end})
  end

  defp blocking_request do
    parent = self()

    task =
      Task.async(fn ->
        check(fn conn ->
          send(parent, :checking)
          assert_receive :continue, 1_000
          conn
        end)
      end)

    assert_receive :checking, 1_000
    task
  end

  defp edit(watcher) do
    send(watcher, {:file_event, self(), {"lib/operately.ex", [:modified]}})
  end

  defp check(callback \\ &Function.identity/1) do
    conn = Plug.Test.conn(:get, "/")
    result = DevChecks.run(conn, fn conn -> callback.(Plug.Conn.assign(conn, :checked, true)) end)
    if result.assigns[:checked], do: :checked, else: :skipped
  end
end
