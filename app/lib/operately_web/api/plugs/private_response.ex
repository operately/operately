defmodule OperatelyWeb.Api.Plugs.PrivateResponse do
  import Plug.Conn, only: [put_resp_header: 3]

  def init(opts), do: opts
  def call(conn, _opts), do: put_resp_header(conn, "cache-control", "private, no-store")
end
