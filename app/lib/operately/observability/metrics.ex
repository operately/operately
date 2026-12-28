defmodule Operately.Observability.Metrics do
  @moduledoc """
  OpenTelemetry metrics, named after the OpenTelemetry semantic conventions
  where one exists. They are exported by the SDK every `OTEL_METRIC_EXPORT_INTERVAL`
  milliseconds (60 seconds by default) to the OpenTelemetry Collector.

  HTTP (from Phoenix):

  - `http.server.request.duration` (histogram, seconds): method, route and status
  - `operately.endpoint.ip_rate_limited` (counter): requests rejected before dispatch, by route category

  Database (from Ecto):

  - `db.client.operation.duration` (histogram, seconds): the time the database took
    to run and return a query, by table
  - `db.client.connection.wait_time` (histogram, seconds): the time a query waited
    for a connection from the pool

  Background jobs (from Oban):

  - `oban.job.duration` (histogram, seconds): by worker, queue and result

  Erlang VM (sampled by the SDK at every export):

  - `beam.memory.usage` (gauge, bytes): by memory type
  - `beam.process.count` (gauge)
  - `beam.run_queue.length` (gauge): processes waiting for a scheduler

  The metrics SDK is experimental in OpenTelemetry for Erlang/Elixir.
  """

  require OpenTelemetryAPIExperimental.Counter, as: Counter
  require OpenTelemetryAPIExperimental.Histogram, as: Histogram
  require OpenTelemetryAPIExperimental.ObservableGauge, as: ObservableGauge

  @handler_id "operately-opentelemetry-metrics"

  @http_duration :"http.server.request.duration"
  @ip_rate_limited :"operately.endpoint.ip_rate_limited"
  @db_duration :"db.client.operation.duration"
  @db_wait_time :"db.client.connection.wait_time"
  @oban_duration :"oban.job.duration"

  @events [
    [:phoenix, :endpoint, :stop],
    [:operately, :endpoint, :ip_rate_limited],
    [:operately, :repo, :query],
    [:oban, :job, :stop],
    [:oban, :job, :exception]
  ]

  # The SDK defaults are made for milliseconds. We record seconds, so the buckets
  # are set here: the OpenTelemetry recommendation for HTTP and database durations.
  @request_boundaries [0.005, 0.01, 0.025, 0.05, 0.075, 0.1, 0.25, 0.5, 0.75, 1.0, 2.5, 5.0, 7.5, 10.0]
  @job_boundaries [0.01, 0.05, 0.1, 0.5, 1.0, 5.0, 10.0, 30.0, 60.0, 300.0]

  @doc """
  The metric views for the SDK (`config :opentelemetry_experimental, views: ...`).
  """
  def views do
    [
      histogram_view(@http_duration, @request_boundaries),
      histogram_view(@db_duration, @request_boundaries),
      histogram_view(@db_wait_time, @request_boundaries),
      histogram_view(@oban_duration, @job_boundaries)
    ]
  end

  defp histogram_view(name, boundaries) do
    %{
      selector: %{instrument_name: name},
      aggregation_module: :otel_aggregation_histogram_explicit,
      aggregation_options: %{explicit_bucket_boundaries: boundaries}
    }
  end

  def setup do
    create_instruments()

    :telemetry.detach(@handler_id)
    :telemetry.attach_many(@handler_id, @events, &__MODULE__.handle_event/4, nil)
  end

  defp create_instruments do
    Counter.create(@ip_rate_limited, %{description: "Requests rejected by the endpoint IP limit", unit: :"{request}"})
    Histogram.create(@http_duration, %{description: "Duration of HTTP server requests", unit: :s})
    Histogram.create(@db_duration, %{description: "Duration of database client operations", unit: :s})
    Histogram.create(@db_wait_time, %{description: "Time spent waiting for a database connection from the pool", unit: :s})
    Histogram.create(@oban_duration, %{description: "Duration of Oban jobs", unit: :s})

    ObservableGauge.create(:"beam.memory.usage", &__MODULE__.memory_measurements/1, [], %{description: "Memory used by the Erlang VM", unit: :By})
    ObservableGauge.create(:"beam.process.count", &__MODULE__.process_count_measurements/1, [], %{description: "Number of Erlang processes", unit: :"{process}"})
    ObservableGauge.create(:"beam.run_queue.length", &__MODULE__.run_queue_measurements/1, [], %{description: "Processes waiting for a scheduler", unit: :"{process}"})
  end

  #
  # Telemetry handlers
  #

  # Telemetry permanently detaches a handler that raises, which would silently
  # stop the metric. Instrumentation must never take the app down, so swallow
  # any error here.
  def handle_event(event, measurements, metadata, config) do
    do_handle_event(event, measurements, metadata, config)
  rescue
    _ -> :ok
  end

  defp do_handle_event([:phoenix, :endpoint, :stop], %{duration: duration}, %{conn: conn}, _config) do
    Histogram.record(@http_duration, to_seconds(duration), http_attributes(conn))
  end

  defp do_handle_event([:operately, :endpoint, :ip_rate_limited], %{count: count}, %{route: route}, _config) do
    Counter.add(@ip_rate_limited, count, %{"operately.route_category" => Atom.to_string(route)})
  end

  defp do_handle_event([:operately, :repo, :query], measurements, metadata, _config) do
    attributes = db_attributes(metadata)

    case operation_time(measurements) do
      nil -> :ok
      seconds -> Histogram.record(@db_duration, seconds, attributes)
    end

    case measurements[:queue_time] do
      nil -> :ok
      queue_time -> Histogram.record(@db_wait_time, to_seconds(queue_time), %{"db.system.name" => "postgresql"})
    end
  end

  defp do_handle_event([:oban, :job, _], %{duration: duration}, metadata, _config) do
    Histogram.record(@oban_duration, to_seconds(duration), oban_attributes(metadata))
  end

  defp do_handle_event(_event, _measurements, _metadata, _config), do: :ok

  #
  # Observable gauges
  #

  def memory_measurements(_args) do
    [:total, :processes, :binary, :ets, :atom, :code]
    |> :erlang.memory()
    |> Enum.map(fn {type, bytes} -> {bytes, %{"beam.memory.type" => Atom.to_string(type)}} end)
  end

  def process_count_measurements(_args) do
    [{:erlang.system_info(:process_count), %{}}]
  end

  def run_queue_measurements(_args) do
    [{:erlang.statistics(:total_run_queue_lengths), %{}}]
  end

  #
  # Attributes
  #

  @doc false
  def http_attributes(conn) do
    %{"http.request.method" => conn.method}
    |> put_present("http.response.status_code", conn.status)
    |> put_present("http.route", route(conn))
  end

  # Phoenix does not keep the matched route on the conn, so look it up from the
  # router. Unmatched requests (404s, probes) get no route, which keeps the
  # attribute low-cardinality.
  defp route(%{private: %{phoenix_router: router}} = conn) do
    case Phoenix.Router.route_info(router, conn.method, conn.request_path, conn.host) do
      %{route: route} -> route
      _ -> nil
    end
  end

  defp route(_conn), do: nil

  @doc false
  def db_attributes(metadata) do
    %{"db.system.name" => "postgresql"}
    |> put_present("db.collection.name", metadata[:source])
    |> put_error_type(metadata[:result])
  end

  @doc false
  def oban_attributes(metadata) do
    %{}
    |> put_present("oban.job.worker", metadata[:worker])
    |> put_present("oban.job.queue", metadata[:queue])
    |> put_present("oban.job.state", metadata[:state] && to_string(metadata[:state]))
  end

  defp put_present(attributes, _key, nil), do: attributes
  defp put_present(attributes, key, value), do: Map.put(attributes, key, value)

  defp put_error_type(attributes, {:error, _}), do: Map.put(attributes, "error.type", "error")
  defp put_error_type(attributes, _), do: attributes

  # The time the database took to run the query and return the result. The time
  # spent waiting for a connection is a separate metric.
  defp operation_time(measurements) do
    case Enum.reject([measurements[:query_time], measurements[:decode_time]], &is_nil/1) do
      [] -> nil
      times -> times |> Enum.sum() |> to_seconds()
    end
  end

  @doc false
  def to_seconds(native_time) do
    System.convert_time_unit(native_time, :native, :microsecond) / 1_000_000
  end
end
