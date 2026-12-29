defmodule OperatelyWeb.Plugs.ApiFailures do
  @moduledoc false

  import Plug.Conn
  require Logger

  alias Operately.AccountRestrictions

  def track(conn, account_id) do
    register_before_send(conn, fn
      %{status: status, assigns: %{current_account: %{id: ^account_id} = account}} = conn when status in [400, 404] ->
        record_failure(conn, fn -> count_failure(account, conn.request_path) end)
        conn

      conn ->
        conn
    end)
  end

  def admin_denied(%{assigns: %{current_account: %{} = account}} = conn) do
    record_failure(conn, fn -> AccountRestrictions.count_admin_denial(account) end)
  end

  def admin_denied(_conn), do: :ok

  # OAuth form submissions have already passed browser CSRF protection.
  def internal_network_blocked(account) do
    record_failure(fn -> AccountRestrictions.count_internal_network_block(account) end)
  end

  defp record_failure(conn, record) do
    if attributable?(conn), do: record_failure(record)
  end

  defp record_failure(record) do
    record.()
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      Logger.warning("Could not record API failure (#{inspect(error.__struct__)})")
  catch
    :exit, {_, {GenServer, :call, _}} ->
      Logger.warning("Could not record API failure because the limiter is unavailable")
  end

  # A rendered image or frame can send the viewer's cookies without the viewer
  # making an API call. Explicit API and CLI tokens identify their own callers.
  defp attributable?(%{assigns: %{api_auth_mode: :api_token}}), do: true
  defp attributable?(%{assigns: %{current_cli_auth_session: %{status: :authenticated}}}), do: true

  defp attributable?(conn) do
    get_req_header(conn, "sec-fetch-dest") in [[], ["empty"]] and
      get_req_header(conn, "sec-fetch-site") != ["cross-site"]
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

  defp normalize_segment(segment) do
    id = OperatelyWeb.Api.Helpers.id_without_comments(segment)

    cond do
      segment =~ ~r/\A[0-9]+\z/ -> ":id"
      segment =~ ~r/\A[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\z/i -> ":id"
      id =~ ~r/\A0[a-v0-9]{3,13}\z/ -> ":id"
      short_uuid?(id) -> ":id"
      true -> segment
    end
  end

  # A base62 operation name can decode to an arbitrary number. Operately's
  # short resource IDs encode UUIDv4 values, sometimes with leading zeroes.
  defp short_uuid?(id) when byte_size(id) in 14..22 do
    case Operately.ShortUuid.decode(id) do
      {:ok, uuid} -> uuid =~ ~r/-4[0-9a-f]{3}-[89ab]/
      _ -> false
    end
  end

  defp short_uuid?(_), do: false
end
