defmodule OperatelyWeb.Mcp.Plugs.ValidateOriginTest do
  use ExUnit.Case, async: false

  import Plug.Conn
  import Plug.Test

  alias OperatelyWeb.Mcp.Plugs.ValidateOrigin

  test "allows requests without an origin header" do
    conn =
      conn(:post, "/mcp")
      |> ValidateOrigin.call([])

    refute conn.halted
    assert conn.status != 403
  end

  test "allows localhost origins when strict validation is enabled" do
    set_strict_origin_validation(true)

    conn =
      conn(:post, "/mcp")
      |> put_req_header("origin", "http://localhost:4567")
      |> ValidateOrigin.call([])

    refute conn.halted
    assert conn.status != 403
  end

  test "rejects unknown origins when strict validation is enabled" do
    set_strict_origin_validation(true)

    conn =
      conn(:post, "/mcp")
      |> put_req_header("origin", "https://evil.example.com")
      |> ValidateOrigin.call([])

    assert conn.halted
    assert conn.status == 403
  end

  test "allows remote MCP client origins when strict validation is disabled" do
    set_strict_origin_validation(false)

    for origin <- ["https://chatgpt.com", "https://chat.openai.com", "https://claude.ai"] do
      conn =
        conn(:post, "/mcp")
        |> put_req_header("origin", origin)
        |> ValidateOrigin.call([])

      refute conn.halted, "expected #{origin} to be allowed"
      assert conn.status != 403
    end
  end

  defp set_strict_origin_validation(enabled) do
    key = :mcp_strict_origin_validation
    previous = Application.fetch_env(:operately, key)
    Application.put_env(:operately, key, enabled)

    on_exit(fn ->
      case previous do
        {:ok, value} -> Application.put_env(:operately, key, value)
        :error -> Application.delete_env(:operately, key)
      end
    end)
  end
end
