defmodule Operately.ObservabilityTest do
  use ExUnit.Case, async: false

  test "is off unless an OTLP endpoint is configured" do
    refute Operately.Observability.enabled?()
    assert Operately.Observability.setup() == :ok
  end
end
