defmodule OperatelyWeb.Plugs.IpRateLimit do
  @behaviour Plug

  import Plug.Conn

  alias Operately.RateLimit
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
    config = Application.fetch_env!(:operately, :endpoint_ip_rate_limit)
    ip = client_ip(conn)

    case RateLimit.check(:endpoint, config, ip: RateLimit.format_ip(ip)) do
      :ok -> %{conn | remote_ip: ip}
      {:error, seconds} -> deny(conn, route, seconds)
    end
  end

  defp client_ip(conn) do
    trusted = Application.fetch_env!(:operately, :trusted_proxies)

    with true <- conn.remote_ip in trusted,
         [forwarded] <- get_req_header(conn, "x-forwarded-for") do
      # Each proxy appends its peer. Anything before the first untrusted hop
      # could have been supplied by the client.
      forwarded
      |> String.split(",")
      |> Enum.reverse()
      |> Enum.reduce_while(conn.remote_ip, fn address, _peer ->
        case :inet.parse_strict_address(:binary.bin_to_list(String.trim(address))) do
          {:ok, ip} -> if ip in trusted, do: {:cont, ip}, else: {:halt, ip}
          _ -> {:halt, conn.remote_ip}
        end
      end)
    else
      _ -> conn.remote_ip
    end
  end

  defp deny(conn, route, seconds) do
    conn =
      if route in [:mcp, :discovery, :oauth_token, :oauth_register] do
        conn |> Cors.put_cors_origin() |> put_resp_header("access-control-expose-headers", "Retry-After")
      else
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
