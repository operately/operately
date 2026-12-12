defmodule Operately.Mcp.ClientMetadata.FetcherTest do
  use ExUnit.Case, async: false
  import Mock

  alias Operately.Mcp.ClientMetadata.{Cache, Fetcher, SafeUrl}
  alias OperatelyWeb.Mcp.ToolConnHelper

  @client_id "https://client.example.com/oauth/client.json"
  @document %{
    "client_id" => @client_id,
    "client_name" => "Example MCP Client",
    "redirect_uris" => ["https://client.example.com/callback"]
  }
  @stream_limit 256
  @socket_timeout 2_000

  setup do
    Cache.clear()
    :ok
  end

  test "returns a cached document without making an http request" do
    handler_id = "cimd-fetcher-cache-hit-#{System.unique_integer([:positive])}"
    test_pid = self()

    :ok =
      :telemetry.attach(
        handler_id,
        [:operately, :mcp, :cimd, :fetch, :stop],
        fn _event, measurements, metadata, pid ->
          send(pid, {:cimd_fetch_telemetry, measurements, metadata})
        end,
        test_pid
      )

    on_exit(fn -> :telemetry.detach(handler_id) end)

    assert :ok = Cache.put(@client_id, @document, 60)

    with_mock Req, [],
      get: fn _url, _opts ->
        flunk("expected cache hit to skip HTTP")
      end do
      assert {:ok, @document} = Fetcher.fetch(@client_id)
    end

    assert_receive {:cimd_fetch_telemetry, %{count: 1},
                    %{client_id: @client_id, result: "ok", cache: "hit"}}
  end

  test "fetches, decodes, and caches a metadata document" do
    handler_id = "cimd-fetcher-cache-miss-#{System.unique_integer([:positive])}"
    test_pid = self()

    :ok =
      :telemetry.attach(
        handler_id,
        [:operately, :mcp, :cimd, :fetch, :stop],
        fn _event, measurements, metadata, pid ->
          send(pid, {:cimd_fetch_telemetry, measurements, metadata})
        end,
        test_pid
      )

    on_exit(fn -> :telemetry.detach(handler_id) end)

    body = Jason.encode!(@document)

    with_http_response(200, body, [{"cache-control", "max-age=120"}], fn ->
      assert {:ok, @document} = Fetcher.fetch(@client_id)
      assert {:ok, @document} = Cache.get(@client_id)
    end)

    assert_receive {:cimd_fetch_telemetry, %{count: 1},
                    %{client_id: @client_id, result: "ok", cache: "miss"}}
  end

  test "does not cache documents when max-age is zero" do
    body = Jason.encode!(@document)

    with_http_response(200, body, [{"cache-control", "max-age=0"}], fn ->
      assert {:ok, @document} = Fetcher.fetch(@client_id)
      assert :miss = Cache.get(@client_id)
    end)
  end

  test "returns unsafe_url when validation fails" do
    with_mock SafeUrl, [], validate: fn _url -> {:error, :unsafe_url} end do
      assert {:error, :unsafe_url} = Fetcher.fetch(@client_id)
    end
  end

  test "returns invalid_response for non-200 responses" do
    with_http_response(404, Jason.encode!(@document), [], fn ->
      assert {:error, :invalid_response} = Fetcher.fetch(@client_id)
      assert :miss = Cache.get(@client_id)
    end)
  end

  test "returns invalid_response for invalid json" do
    with_http_response(200, "not-json", [], fn ->
      assert {:error, :invalid_response} = Fetcher.fetch(@client_id)
    end)
  end

  test "rejects a document that exceeds the default limit" do
    oversized_body = @document |> Jason.encode!() |> String.pad_trailing(32_769)

    with_http_response(200, oversized_body, [], fn ->
      assert {:error, :invalid_response} = Fetcher.fetch(@client_id)
    end)
  end

  test "returns fetch_failed for transport errors" do
    with_mocks [
      {SafeUrl, [], [validate: fn _url -> :ok end]},
      {Req, [], [get: fn _url, _opts -> {:error, :timeout} end]}
    ] do
      assert {:error, :fetch_failed} = Fetcher.fetch(@client_id)
    end
  end

  test "returns rate_limited when url fetch quota is exceeded" do
    ToolConnHelper.with_rate_limits(%{cimd_fetch_url: %{limit: 1, period_seconds: 60, keys: [:client_id]}}, fn ->
      body = Jason.encode!(@document)

      with_http_response(200, body, [{"cache-control", "max-age=0"}], fn ->
        assert {:ok, @document} = Fetcher.fetch(@client_id)
        assert {:error, :rate_limited} = Fetcher.fetch(@client_id)
      end)
    end)
  end

  test "cache hits do not consume fetch rate limit quota" do
    ToolConnHelper.with_rate_limits(%{cimd_fetch_url: %{limit: 1, period_seconds: 60, keys: [:client_id]}}, fn ->
      assert :ok = Cache.put(@client_id, @document, 60)

      with_mock Req, [],
        get: fn _url, _opts ->
          flunk("expected cache hit to skip HTTP and rate limit")
        end do
        assert {:ok, @document} = Fetcher.fetch(@client_id)
        assert {:ok, @document} = Fetcher.fetch(@client_id)
      end
    end)
  end

  describe "streamed responses" do
    setup do
      previous_limit = Application.fetch_env(:operately, :mcp_cimd_max_response_bytes)
      Application.put_env(:operately, :mcp_cimd_max_response_bytes, @stream_limit)

      on_exit(fn ->
        case previous_limit do
          {:ok, limit} -> Application.put_env(:operately, :mcp_cimd_max_response_bytes, limit)
          :error -> Application.delete_env(:operately, :mcp_cimd_max_response_bytes)
        end
      end)

      {:ok, listener} = :gen_tcp.listen(0, [:binary, active: false, ip: {127, 0, 0, 1}, packet: :http_bin])
      {:ok, port} = :inet.port(listener)
      url = "http://127.0.0.1:#{port}/oauth/client.json"

      %{listener: listener, url: url, document: %{@document | "client_id" => url}}
    end

    test "closes an oversized response before it finishes", %{url: url, document: document} = context do
      body = document |> Jason.encode!() |> String.pad_trailing(@stream_limit)

      {result, _headers, socket_result} =
        fetch_stream(context, [], fn socket ->
          :ok = send_chunk(socket, body)
          :ok = send_chunk(socket, " ")
          wait_for_early_close(socket)
        end)

      assert result == {:error, :invalid_response}
      assert :miss = Cache.get(url)
      assert socket_result == {:error, :closed}
    end

    test "decodes and caches a response below the limit", %{url: url, document: document} = context do
      body = Jason.encode!(document)
      assert byte_size(body) < @stream_limit

      assert {{:ok, ^document}, _headers, :ok} = fetch_stream(context, [], &send_document(&1, body))
      assert {:ok, ^document} = Cache.get(url)
    end

    test "accepts a response of exactly the configured size", %{url: url, document: document} = context do
      body = document |> Jason.encode!() |> String.pad_trailing(@stream_limit)

      assert {{:ok, ^document}, _headers, :ok} = fetch_stream(context, ["content-encoding: Identity\r\n"], &send_document(&1, body))
      assert {:ok, ^document} = Cache.get(url)
    end

    test "requests identity encoding and closes a gzip response", %{url: url, document: document} = context do
      {result, headers, socket_result} =
        fetch_stream(context, ["content-encoding: gzip\r\n"], fn socket ->
          :ok = send_chunk(socket, :zlib.gzip(Jason.encode!(document)))
          wait_for_early_close(socket)
        end)

      assert headers["accept-encoding"] == "identity"
      assert result == {:error, :invalid_response}
      assert :miss = Cache.get(url)
      assert socket_result == {:error, :closed}
    end
  end

  defp with_http_response(status, body, headers, fun) do
    plug = fn conn ->
      headers
      |> Enum.reduce(conn, fn {name, value}, conn -> Plug.Conn.put_resp_header(conn, name, value) end)
      |> Plug.Conn.send_resp(status, body)
    end

    with_mocks [
      {SafeUrl, [], [validate: fn @client_id -> :ok end]},
      {Req, [:passthrough], [get: fn @client_id, opts -> :meck.passthrough([@client_id, Keyword.put(opts, :plug, plug)]) end]}
    ] do
      fun.()
    end
  end

  defp fetch_stream(%{listener: listener, url: url}, response_headers, send_body) do
    server =
      Task.async(fn ->
        {:ok, socket} = :gen_tcp.accept(listener, @socket_timeout)
        {:ok, {:http_request, :GET, _, _}} = :gen_tcp.recv(socket, 0, @socket_timeout)
        request_headers = receive_headers(socket, %{})

        :ok = :inet.setopts(socket, packet: :raw)
        :ok = :gen_tcp.send(socket, ["HTTP/1.1 200 OK\r\ntransfer-encoding: chunked\r\n", response_headers, "\r\n"])

        {request_headers, send_body.(socket)}
      end)

    result =
      with_mock SafeUrl, [], validate: fn ^url -> :ok end do
        Fetcher.fetch(url)
      end

    {request_headers, socket_result} = Task.await(server)
    {result, request_headers, socket_result}
  end

  defp receive_headers(socket, headers) do
    case :gen_tcp.recv(socket, 0, @socket_timeout) do
      {:ok, {:http_header, _, name, _, value}} -> receive_headers(socket, Map.put(headers, name |> to_string() |> String.downcase(), value))
      {:ok, :http_eoh} -> headers
    end
  end

  defp send_document(socket, body) do
    split = div(byte_size(body), 2)
    <<first::binary-size(split), last::binary>> = body
    :ok = send_chunk(socket, first)
    :ok = send_chunk(socket, last)
    :gen_tcp.send(socket, "0\r\n\r\n")
  end

  defp send_chunk(socket, chunk) do
    :gen_tcp.send(socket, [Integer.to_string(byte_size(chunk), 16), "\r\n", chunk, "\r\n"])
  end

  defp wait_for_early_close(socket) do
    result = :gen_tcp.recv(socket, 0, @socket_timeout)

    # Finish the response if the client is still waiting, before its receive timeout.
    if result == {:error, :timeout}, do: :gen_tcp.send(socket, "0\r\n\r\n")

    result
  end
end
