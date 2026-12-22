defmodule OperatelyWeb.Plugs.AccountAccess do
  import Plug.Conn

  def init(opts), do: opts

  def call(%{method: "DELETE", path_info: ["accounts", "log_out"]} = conn, _opts), do: conn

  def call(%{assigns: %{current_account: %{} = account}} = conn, _opts) do
    case Operately.AccountRestrictions.check_access(account) do
      :ok -> conn
      {:error, reason} -> deny(conn, reason)
    end
  end

  def call(conn, _opts), do: conn

  def deny(%{assigns: %{api_auth_mode: :mcp_oauth}} = conn, {:rate_limited, seconds}) do
    OperatelyWeb.Mcp.Plugs.RateLimitToolsCall.deny(conn, seconds)
  end

  def deny(%{path_info: ["oauth", "authorize"]} = conn, {:rate_limited, seconds}) do
    OperatelyWeb.Mcp.Plugs.RateLimitOAuth.deny(conn, :oauth_authorize, seconds)
  end

  def deny(conn, {:rate_limited, seconds}) do
    conn
    |> put_resp_header("retry-after", Integer.to_string(seconds))
    |> put_status(429)
    |> Phoenix.Controller.json(%{error: "rate_limited"})
    |> halt()
  end

  def deny(conn, :forbidden), do: conn |> send_resp(403, "") |> halt()
end
