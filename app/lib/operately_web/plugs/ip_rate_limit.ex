defmodule OperatelyWeb.Plugs.IpRateLimit do
  @behaviour Plug

  import Plug.Conn

  alias Operately.RateLimit
  alias Operately.SecurityLimits
  alias OperatelyWeb.Api.Plugs.PublicCuratedTemplateHeaders
  alias OperatelyWeb.Mcp.Plugs.{Cors, RateLimitOAuth, RateLimitToolsCall}
  alias OperatelyWeb.Plugs.AccountAccess

  def init(opts), do: opts

  def call(conn, _opts) do
    # Match decoded segments like Phoenix, without decoding the entire path.
    case conn.path_info |> Enum.take(2) |> Enum.map(&URI.decode/1) do
      ["api" | _] -> check(conn, :api)
      ["admin", "api"] -> check(conn, :api)
      ["accounts", action] when action in ["auth", "log_in"] -> check(conn, :login)
      [path | _] when path in ["log_in", "cli-login"] -> check(conn, :login)
      ["desktop", "avatars"] -> conn
      ["desktop" | _] -> check(conn, :login)
      ["oauth", "authorize"] -> check(conn, :oauth_authorize)
      ["oauth", "token"] -> check(conn, :oauth_token)
      ["oauth", "register"] -> check(conn, :oauth_register)
      [".well-known", path] when path in ["oauth-protected-resource", "oauth-authorization-server", "openid-configuration"] -> check(conn, :discovery)
      ["mcp" | _] -> check(conn, :mcp)
      _ -> conn
    end
  end

  defp check(conn, route) do
    config = SecurityLimits.ip_requests()
    ip = client_ip(conn)

    case RateLimit.check(:endpoint, config, ip: RateLimit.format_ip(ip)) do
      :ok -> %{conn | remote_ip: ip}
      {:error, seconds} -> deny(conn, route, seconds)
    end
  end

  defp client_ip(conn) do
    trusted = Application.fetch_env!(:operately, :trusted_proxies)
    peer = normalize_ip(conn.remote_ip)

    with true <- peer in trusted,
         [forwarded] <- get_req_header(conn, "x-forwarded-for") do
      # Each proxy appends its peer. Anything before the first untrusted hop
      # could have been supplied by the client.
      forwarded
      |> String.split(",")
      |> Enum.reverse()
      |> Enum.reduce_while(peer, fn address, _peer ->
        case parse_ip(address) do
          {:ok, ip} -> if ip in trusted, do: {:cont, ip}, else: {:halt, ip}
          _ -> {:halt, peer}
        end
      end)
    else
      _ -> peer
    end
  end

  def parse_ip(address) do
    with {:ok, ip} <- :inet.parse_strict_address(:binary.bin_to_list(String.trim(address))) do
      {:ok, normalize_ip(ip)}
    end
  end

  # The dual-stack production listener can report IPv4 peers as ::ffff:a.b.c.d.
  defp normalize_ip({0, 0, 0, 0, 0, 0xFFFF, _, _} = ip), do: :inet.ipv4_mapped_ipv6_address(ip)
  defp normalize_ip(ip), do: ip

  defp deny(conn, route, seconds) do
    # Early rejections never reach Plug.Telemetry. Keep the labels independent of user input.
    :telemetry.execute([:operately, :endpoint, :ip_rate_limited], %{count: 1}, %{route: route})

    conn =
      cond do
        route in [:mcp, :discovery, :oauth_token, :oauth_register] ->
          conn |> Cors.put_cors_origin() |> put_resp_header("access-control-expose-headers", "Retry-After")

        PublicCuratedTemplateHeaders.cors_request?(conn) ->
          conn
          |> put_resp_header("access-control-allow-origin", "*")
          |> put_resp_header("access-control-expose-headers", "Retry-After")
          |> put_resp_header("cache-control", "no-store")

        true ->
          conn
      end

    case route do
      :mcp -> RateLimitToolsCall.deny(conn, seconds)
      :oauth_authorize -> RateLimitOAuth.deny(Phoenix.Controller.put_format(conn, "html"), route, seconds)
      action when action in [:oauth_token, :oauth_register] -> RateLimitOAuth.deny(conn, action, seconds)
      _ -> AccountAccess.deny(conn, {:rate_limited, seconds})
    end
  end
end
