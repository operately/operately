defmodule Operately.Observability do
  @moduledoc """
  OpenTelemetry for the app: traces and metrics, sent to the OpenTelemetry
  Collector over OTLP.

  It is off unless `OTEL_EXPORTER_OTLP_ENDPOINT` is set (see `config/runtime.exs`),
  so development, tests and self-hosted installations are not affected.

  - Traces: Cowboy (server span), Phoenix (route), Ecto (queries) and Oban (jobs).
  - Metrics: see `Operately.Observability.Metrics`.

  Logs are not sent through OpenTelemetry. They are shipped from the Docker log
  files by the collector, and sending them twice would duplicate them.
  """

  require Logger

  def enabled? do
    Application.get_env(:operately, :otel_enabled, false)
  end

  def setup do
    if enabled?(), do: setup_instrumentation()

    :ok
  end

  # An observability problem must never stop the app from starting.
  defp setup_instrumentation do
    :opentelemetry_cowboy.setup()
    OpentelemetryPhoenix.setup(adapter: :cowboy2)
    OpentelemetryEcto.setup([:operately, :repo])
    OpentelemetryOban.setup()

    Operately.Observability.Metrics.setup()
  rescue
    error ->
      Logger.warning("OpenTelemetry setup failed: #{Exception.message(error)}")
  end
end
