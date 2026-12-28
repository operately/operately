defmodule Operately.RateLimitTest do
  use ExUnit.Case, async: false

  alias Operately.RateLimit

  test "rules have independent counters for the same account" do
    config = %{limit: 1, period_seconds: 60, keys: [:account_id]}
    account_id = Ecto.UUID.generate()

    assert :ok = RateLimit.check(:requests, config, account_id: account_id)
    assert {:error, retry_after} = RateLimit.check(:requests, config, account_id: account_id)
    assert retry_after in 1..60
    assert :ok = RateLimit.check(:uploads, config, account_id: account_id)
  end
end
