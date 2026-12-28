defmodule Operately.Observability.MetricsTest do
  use ExUnit.Case, async: false

  alias Operately.Observability.Metrics

  describe "to_seconds/1" do
    test "converts native time to seconds" do
      native = System.convert_time_unit(1_500, :millisecond, :native)

      assert Metrics.to_seconds(native) == 1.5
    end
  end

  describe "http_attributes/1" do
    test "has the method, status and route" do
      conn = %Plug.Conn{method: "GET", status: 200, host: "localhost", request_path: "/health", private: %{phoenix_router: OperatelyWeb.Router}}

      assert Metrics.http_attributes(conn) == %{
               "http.request.method" => "GET",
               "http.response.status_code" => 200,
               "http.route" => "/health"
             }
    end

    test "uses the route pattern, not the path, so the attribute stays low-cardinality" do
      conn = %Plug.Conn{method: "GET", status: 200, host: "localhost", request_path: "/no/such/page", private: %{phoenix_router: OperatelyWeb.Router}}

      assert Metrics.http_attributes(conn)["http.route"] == "/*page"
    end

    test "leaves out the route and the status when they are not known" do
      conn = %Plug.Conn{method: "POST", status: nil, private: %{}}

      assert Metrics.http_attributes(conn) == %{"http.request.method" => "POST"}
    end
  end

  describe "db_attributes/1" do
    test "has the system and the table" do
      assert Metrics.db_attributes(%{source: "people", result: {:ok, %{}}}) == %{
               "db.system.name" => "postgresql",
               "db.collection.name" => "people"
             }
    end

    test "marks failed queries and leaves out an unknown table" do
      assert Metrics.db_attributes(%{source: nil, result: {:error, :timeout}}) == %{
               "db.system.name" => "postgresql",
               "error.type" => "error"
             }
    end
  end

  describe "oban_attributes/1" do
    test "has the worker, the queue and the state" do
      metadata = %{worker: "Operately.Jobs.Example", queue: :default, state: :success}

      assert Metrics.oban_attributes(metadata) == %{
               "oban.job.worker" => "Operately.Jobs.Example",
               "oban.job.queue" => :default,
               "oban.job.state" => "success"
             }
    end

    test "leaves out what is missing" do
      assert Metrics.oban_attributes(%{}) == %{}
    end
  end

  describe "views/0" do
    test "sets the buckets of every histogram in seconds" do
      views = Metrics.views()

      names = Enum.map(views, & &1.selector.instrument_name)

      assert names == [:"http.server.request.duration", :"db.client.operation.duration", :"db.client.connection.wait_time", :"oban.job.duration"]

      for view <- views do
        assert view.aggregation_module == :otel_aggregation_histogram_explicit
        assert Enum.sort(view.aggregation_options.explicit_bucket_boundaries) == view.aggregation_options.explicit_bucket_boundaries
      end
    end
  end

  describe "observable gauges" do
    test "report the memory by type" do
      measurements = Metrics.memory_measurements([])

      types = Enum.map(measurements, fn {_bytes, attributes} -> attributes["beam.memory.type"] end)

      assert types == ["total", "processes", "binary", "ets", "atom", "code"]
      assert Enum.all?(measurements, fn {bytes, _} -> is_integer(bytes) and bytes > 0 end)
    end

    test "report the process count and the run queue" do
      assert [{count, %{}}] = Metrics.process_count_measurements([])
      assert count > 0

      assert [{length, %{}}] = Metrics.run_queue_measurements([])
      assert is_integer(length) and length >= 0
    end
  end

  describe "setup/0" do
    @handler_id "operately-opentelemetry-metrics"
    @events [[:phoenix, :endpoint, :stop], [:operately, :endpoint, :ip_rate_limited], [:operately, :repo, :query], [:oban, :job, :stop], [:oban, :job, :exception]]

    setup do
      on_exit(fn -> :telemetry.detach(@handler_id) end)
    end

    test "attaches a handler to every event" do
      Metrics.setup()

      for event <- @events do
        assert length(our_handlers(event)) == 1
      end
    end

    test "can be called again" do
      Metrics.setup()
      Metrics.setup()

      for event <- @events do
        assert length(our_handlers(event)) == 1
      end
    end

    test "does not fail, or get detached, when an event has unexpected data" do
      Metrics.setup()

      :telemetry.execute([:phoenix, :endpoint, :stop], %{duration: :not_a_number}, %{conn: %Plug.Conn{}})

      assert Enum.any?(:telemetry.list_handlers([:phoenix, :endpoint, :stop]), &(&1.id == "operately-opentelemetry-metrics"))
    end

    test "handles the events without failing" do
      Metrics.setup()

      conn = %Plug.Conn{method: "GET", status: 200, host: "localhost", request_path: "/health", private: %{phoenix_router: OperatelyWeb.Router}}
      native = System.convert_time_unit(25, :millisecond, :native)

      :telemetry.execute([:phoenix, :endpoint, :stop], %{duration: native}, %{conn: conn})
      :telemetry.execute([:operately, :endpoint, :ip_rate_limited], %{count: 1}, %{route: :api})

      :telemetry.execute(
        [:operately, :repo, :query],
        %{query_time: native, decode_time: native, queue_time: native, total_time: native * 3, idle_time: 0},
        %{source: "people", result: {:ok, %{}}}
      )

      :telemetry.execute([:operately, :repo, :query], %{query_time: nil, decode_time: nil, queue_time: nil}, %{source: nil, result: {:ok, %{}}})
      :telemetry.execute([:oban, :job, :stop], %{duration: native}, %{worker: "Operately.Jobs.Example", queue: :default, state: :success})
      :telemetry.execute([:oban, :job, :exception], %{duration: native}, %{worker: "Operately.Jobs.Example", queue: :default, state: :failure})

      # Telemetry detaches a handler that crashes, so none of them did.
      for event <- @events do
        assert length(our_handlers(event)) == 1
      end
    end

    defp our_handlers(event) do
      event |> :telemetry.list_handlers() |> Enum.filter(&(&1.id == @handler_id))
    end
  end
end
