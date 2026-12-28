defmodule Operately.Mcp.RateLimit do
  @moduledoc """
  Rate limits for MCP OAuth, client metadata fetches, and tool calls.
  """

  alias Operately.RateLimit

  def check(action, opts) when is_atom(action) and is_list(opts) do
    if Application.get_env(:operately, :mcp_rate_limits_enabled, true) do
      config = Application.fetch_env!(:operately, :mcp_rate_limits) |> Map.fetch!(action)
      RateLimit.check({:mcp, action}, config, opts)
    else
      :ok
    end
  end

  defdelegate format_ip(ip), to: RateLimit
  defdelegate clear(), to: RateLimit
end
