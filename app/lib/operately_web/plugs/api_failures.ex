defmodule OperatelyWeb.Plugs.ApiFailures do
  @moduledoc false

  import Plug.Conn

  alias Operately.AccountRestrictions

  def track(conn, account_id) do
    register_before_send(conn, fn
      %{status: status, assigns: %{current_account: %{id: ^account_id} = account}} = conn when status in [400, 404] ->
        count_failure(account, conn.request_path)
        conn

      conn ->
        conn
    end)
  end

  # Forwarded APIs have already stripped their prefix from path_info.
  # request_path retains the full route and excludes the query string.
  defp count_failure(account, path) do
    segments = path |> String.split("/", trim: true) |> Enum.map(&URI.decode/1)

    case segments do
      ["api" | _] -> AccountRestrictions.count_failed_path(account, normalize(segments))
      ["admin", "api" | _] -> AccountRestrictions.count_failed_path(account, normalize(segments))
      _ -> :ok
    end
  end

  defp normalize(segments), do: Enum.map_join(segments, "/", &normalize_segment/1)

  # Operately links can prefix a short UUID or company ID with a readable slug.
  defp normalize_segment(segment) do
    cond do
      segment =~ ~r/\A[0-9]+\z/ -> ":id"
      segment =~ ~r/\A[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\z/i -> ":id"
      segment =~ ~r/(?:\A|-)(?:[A-Za-z0-9]{20,22}|0[a-v0-9]{3,13})\z/ -> ":id"
      true -> segment
    end
  end
end
