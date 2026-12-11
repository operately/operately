defmodule OperatelyWeb.Api.Plugs.PrivateResponse do
  import Plug.Conn, only: [put_resp_header: 3]

  def init(opts), do: Keyword.fetch!(opts, :only)

  def call(conn, only) do
    endpoint = {conn.assigns[:turbo_req_type], conn.assigns[:turbo_req_name]}

    if endpoint in only do
      put_resp_header(conn, "cache-control", "private, no-store")
    else
      conn
    end
  end
end
