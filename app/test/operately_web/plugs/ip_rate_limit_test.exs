defmodule OperatelyWeb.Plugs.IpRateLimitTest do
  use ExUnit.Case, async: false

  import Phoenix.ConnTest
  import Plug.Conn

  alias OperatelyWeb.Plugs.IpRateLimit

  @endpoint OperatelyWeb.Endpoint
  @proxy {10, 0, 0, 1}

  setup do
    previous_limit = Application.fetch_env!(:operately, :endpoint_ip_rate_limit)
    previous_proxies = Application.fetch_env!(:operately, :trusted_proxies)

    Application.put_env(:operately, :endpoint_ip_rate_limit, %{limit: 1, period_seconds: 60, keys: [:ip]})
    Application.put_env(:operately, :trusted_proxies, [@proxy, {10, 0, 0, 2}])
    Operately.RateLimit.clear()

    on_exit(fn ->
      Application.put_env(:operately, :endpoint_ip_rate_limit, previous_limit)
      Application.put_env(:operately, :trusted_proxies, previous_proxies)
      Operately.RateLimit.clear()
    end)
  end

  test "shares one IP budget across routes and rejects before parsing or authentication" do
    assert get(build_conn(), "/mcp").status == 401

    conn =
      build_conn()
      |> put_req_header("content-type", "application/json")
      |> put_req_header("authorization", "Bearer token")
      |> post("/api/external/v1/tasks/create", "{")

    assert json_response(conn, 429) == %{"error" => "rate_limited"}
    assert [seconds] = get_resp_header(conn, "retry-after")
    assert String.to_integer(seconds) in 1..60
    assert %Plug.Conn.Unfetched{} = conn.body_params
  end

  test "emits one rejection per blocked request with only the route category" do
    event = [:operately, :endpoint, :ip_rate_limited]
    ref = :telemetry_test.attach_event_handlers(self(), [event])
    on_exit(fn -> :telemetry.detach(ref) end)

    assert get(build_conn(), "/mcp").status == 401
    assert get(build_conn(), "/cli-login/private-id/approve?token=secret").status == 429
    assert_received {^event, ^ref, %{count: 1}, metadata}
    assert metadata == %{route: :login}
    refute_received {^event, ^ref, _, _}
  end

  test "covers API, sign-in and admin routes, including encoded segments" do
    assert get(build_conn(), "/mcp").status == 401

    assert post(build_conn(), "/accounts/log_in").status == 429

    for path <- ~w(/api/v2/get_theme /%61pi/v2/get_theme /admin/api/v1/get_companies /accounts/auth/google/callback /log_in /cli-login/id/approve /desktop/finish) do
      assert get(build_conn(), path).status == 429, path
    end
  end

  test "rejects subscription handshakes before socket authentication" do
    assert get(build_conn(), "/mcp").status == 401
    conn = get(build_conn(), "/api/v2/subscriptions/websocket")
    assert conn.status == 429
    assert [_] = get_resp_header(conn, "retry-after")
  end

  test "public template clients can read the retry delay across origins" do
    assert get(build_conn(), "/mcp").status == 401
    conn = get(build_conn(), "/api/v2/curated_templates/list")
    assert conn.status == 429
    assert get_resp_header(conn, "access-control-allow-origin") == ["*"]
    assert get_resp_header(conn, "access-control-expose-headers") == ["Retry-After"]
    assert get_resp_header(conn, "cache-control") == ["no-store"]
  end

  test "preserves MCP and OAuth error formats and exposes the retry delay to browser clients" do
    assert get(build_conn(), "/mcp").status == 401

    assert html_response(get(build_conn(), "/oauth/authorize"), 429)
    assert %{"error" => "temporarily_unavailable"} = json_response(post(build_conn(), "/oauth/token"), 429)
    assert %{"error" => "temporarily_unavailable"} = json_response(post(build_conn(), "/oauth/register"), 429)
    assert get(build_conn(), "/.well-known/oauth-protected-resource/mcp").status == 429

    conn = build_conn() |> put_req_header("origin", "https://client.example") |> post("/mcp")
    assert %{"jsonrpc" => "2.0", "id" => nil, "error" => %{}} = json_response(conn, 429)
    assert get_resp_header(conn, "access-control-allow-origin") == ["https://client.example"]
    assert get_resp_header(conn, "access-control-expose-headers") == ["Retry-After"]
  end

  test "excludes sign-out, health checks, webhooks, assets and unrelated pages" do
    assert get(build_conn(), "/mcp").status == 401

    for conn <- [
          Plug.Test.conn(:delete, "/accounts/log_out"),
          Plug.Test.conn(:post, "/webhooks/polar"),
          Plug.Test.conn(:get, "/health"),
          Plug.Test.conn(:get, "/assets/app.js"),
          Plug.Test.conn(:get, "/.well-known/acme-challenge/token"),
          Plug.Test.conn(:get, "/desktop/avatars/id"),
          Plug.Test.conn(:get, "/")
        ] do
      assert IpRateLimit.call(conn, []) == conn, conn.request_path
    end
  end

  test "ignores forwarded addresses from untrusted peers and isolates different peers" do
    assert request({192, 0, 2, 1}, "203.0.113.1").status == 401
    assert request({192, 0, 2, 1}, "203.0.113.2").status == 429
    assert request({192, 0, 2, 2}, "203.0.113.1").status == 401
  end

  test "walks a trusted proxy chain only as far as the first untrusted address" do
    assert request(@proxy, "203.0.113.1, 2001:db8::1, 10.0.0.2").status == 401
    assert request(@proxy, "203.0.113.2, 2001:db8::1, 10.0.0.2").status == 429
    assert request(@proxy, "2001:db8::2").status == 401
  end

  test "treats IPv4-mapped peers and forwarded addresses like their IPv4 equivalents" do
    mapped_proxy = :inet.ipv4_mapped_ipv6_address(@proxy)
    assert request(mapped_proxy, "::ffff:192.0.2.1, ::ffff:10.0.0.2").status == 401
    assert request(@proxy, "192.0.2.1").status == 429
    assert request(mapped_proxy, "192.0.2.2").status == 401
  end

  test "falls back to the peer when the proxy supplies no usable address" do
    assert request(@proxy, "203.0.113.1, unknown").status == 401
    assert get(%{build_conn() | remote_ip: @proxy}, "/mcp").status == 429
  end

  defp request(peer, forwarded) do
    %{build_conn() | remote_ip: peer}
    |> put_req_header("x-forwarded-for", forwarded)
    |> get("/mcp")
  end
end
