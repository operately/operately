defmodule Operately.RateLimitTest do
  use ExUnit.Case, async: false

  alias Operately.RateLimit

  test "a flag retries with the same signal until recorded, then stays quiet for the window" do
    account = Ecto.UUID.generate()
    config = %{limit: 1, period_seconds: 300}

    assert {:error, signal} = RateLimit.signal_once(:denials, config, account, fn id -> {:error, id} end)
    assert {:ok, ^signal} = RateLimit.signal_once(:denials, config, account, fn id -> {:ok, id} end)
    assert :ok = RateLimit.signal_once(:denials, config, account, fn _ -> flunk("already recorded") end)
  end

  test "distinct values expire with their window" do
    config = %{limit: 2, period_seconds: 1}
    account = Ecto.UUID.generate()
    assert :ok = RateLimit.check_distinct(:failures, config, account, "a")
    Process.sleep(1_100)
    assert :ok = RateLimit.check_distinct(:failures, config, account, "b")
  end

  test "concurrent distinct crossings share one signal until released" do
    config = %{limit: 2, period_seconds: 60}
    account = Ecto.UUID.generate()
    assert :ok = RateLimit.check_distinct(:failures, config, account, "a")

    signals =
      1..8
      |> Task.async_stream(fn n -> RateLimit.check_distinct(:failures, config, account, "path-#{n}") end)
      |> Enum.uniq()

    assert [{:ok, {:reached, signal}}] = signals
    assert :ok = RateLimit.check_distinct(:failures, config, account, "c", signal)
    assert {:reached, next} = RateLimit.check_distinct(:failures, config, account, "d")
    refute next == signal
  end

  test "rules have independent counters for the same account" do
    config = %{limit: 1, period_seconds: 60, keys: [:account_id]}
    account_id = Ecto.UUID.generate()

    assert :ok = RateLimit.check(:requests, config, account_id: account_id)
    assert {:error, retry_after} = RateLimit.check(:requests, config, account_id: account_id)
    assert retry_after in 1..60
    assert :ok = RateLimit.check(:uploads, config, account_id: account_id)
  end
end
