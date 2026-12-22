defmodule TurboConnect.Plugs.Dispatch do
  @moduledoc """
  Assumes that the request has been matched and resolved by the
  `TurboConnect.Plugs.Match` plug. This plug calls the handler for the
  resolved request.
  """

  use Gettext, backend: OperatelyWeb.Gettext
  require Logger
  import Plug.Conn

  def init(_), do: []

  def call(conn, _opts) do
    inputs = conn.assigns.turbo_api.prepare_inputs(conn, conn.assigns.turbo_inputs)
    res = conn.assigns.turbo_req_handler.call(conn, inputs)

    case res do
      {:ok, result} ->
        ok(conn, result)

      {:ok, result, %Plug.Conn{} = updated_conn} ->
        ok(updated_conn, result)

      {:error, :not_found} ->
        not_found(conn, gettext("The requested resource was not found"))

      {:error, :not_found, message} ->
        not_found(conn, message)

      {:error, :gone, message} ->
        conn
        |> put_resp_content_type("application/json")
        |> send_resp(410, Jason.encode!(%{error: "Gone", message: message}))

      {:error, :bad_request} ->
        bad_request(conn, gettext("The request was malformed"))

      {:error, :bad_request, message} ->
        bad_request(conn, message)

      {:error, :bad_request, message, details} ->
        bad_request(conn, message, details)

      {:error, {:rate_limited, _} = reason} ->
        OperatelyWeb.Plugs.AccountAccess.deny(conn, reason)

      {:error, :forbidden} ->
        forbidden(conn, gettext("You don't have permission to perform this action"))

      {:error, :forbidden, message} ->
        forbidden(conn, message)

      {:error, :unauthorized} ->
        unauthorized(conn, gettext("Authentication required"))

      {:error, :unauthorized, message} ->
        unauthorized(conn, message)

      {:error, :internal_server_error} ->
        internal_server_error(conn, gettext("An unexpected error occurred"))

      {:error, message} ->
        Logger.error("Unexpected result from #{conn.assigns.turbo_req_name}: {:error, #{inspect(message)}}")

        internal_server_error(conn, gettext("An unexpected error occurred"))

      e ->
        Logger.error("Unexpected return value from #{conn.assigns.turbo_req_name} handler: #{inspect(e)}")

        internal_server_error(conn, gettext("An unexpected error occurred"))
    end
  rescue
    e ->
      # Let the outer database error boundary return 503 instead of the generic 500 below.
      if OperatelyWeb.DatabaseErrors.queue_timeout?(e) do
        reraise e, __STACKTRACE__
      end

      Logger.error(Exception.format(:error, e, __STACKTRACE__),
        crash_reason: {e, __STACKTRACE__},
        sentry: [tags: %{error_code: "internal_server_error"}, extra: %{endpoint: conn.request_path}]
      )

      internal_server_error(conn, gettext("An unexpected error occurred"))
  end

  defp ok(conn, result) do
    response = conn.assigns.turbo_api.prepare_response(conn, result)

    conn
    |> put_resp_content_type("application/json")
    |> send_resp(200, Jason.encode!(response))
  end

  defp not_found(conn, message) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(404, Jason.encode!(%{error: "Not found", message: message}))
  end

  defp bad_request(conn, message) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(400, Jason.encode!(%{error: "Bad request", message: message}))
  end

  defp bad_request(conn, message, details) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(400, Jason.encode!(%{error: "Bad request", message: message, details: details}))
  end

  defp forbidden(conn, message) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(403, Jason.encode!(%{error: "Forbidden", message: message}))
  end

  defp unauthorized(conn, message) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(401, Jason.encode!(%{error: "Unauthorized", message: message}))
  end

  defp internal_server_error(conn, message) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(500, Jason.encode!(%{error: "Internal server error", message: message}))
  end
end
