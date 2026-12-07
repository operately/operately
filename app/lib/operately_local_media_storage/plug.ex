defmodule OperatelyLocalMediaStorage.Plug do
  use Plug.Router

  plug Plug.Logger
  plug :match
  plug :verify_token
  plug :dispatch

  get "*path" do
    path = normalize_path(path)
    disposition = conn.query_params["disposition"]
    filename = conn.query_params["filename"] || path

    try do
      content_type = OperatelyLocalMediaStorage.ContentType.identify("/media/#{path}")
      disposition = if content_type && disposition in [nil, "inline"], do: "inline", else: "attachment"

      conn
      |> put_cache_headers()
      |> put_resp_content_type(content_type || "application/octet-stream", nil)
      |> put_resp_header("x-content-type-options", "nosniff")
      |> put_content_disposition(disposition, filename)
      |> send_file(200, "/media/#{path}")
    rescue
      error in File.Error ->
        if error.reason == :enoent do
          json_response(conn, 404, %{message: "File not found"})
        else
          reraise error, __STACKTRACE__
        end
    end
  end

  put "*path" do
    path = normalize_path(path)
    source = conn.body_params["file"].path

    case Operately.Blobs.Upload.Local.upload_path(path, source) do
      {:ok, _blob} -> json_response(conn, 200, %{message: "File uploaded successfully"})
      {:error, :invalid_status} -> send_resp(conn, 409, "")
      {:error, :not_found} -> send_resp(conn, 404, "")
    end
  end

  match _ do
    send_resp(conn, 401, "Unauthorized")
  end

  #
  # Utils
  #

  def put_cache_headers(conn) do
    conn |> Plug.Conn.put_resp_header("cache-control", "public, max-age=31536000, immutable")
  end

  def put_content_disposition(conn, disposition, filename) do
    encoded_filename = URI.encode(filename, &URI.char_unreserved?/1)
    header = ~s(#{disposition}; filename="#{encoded_filename}")
    header = if encoded_filename == filename, do: header, else: header <> "; filename*=utf-8''#{encoded_filename}"
    Plug.Conn.put_resp_header(conn, "content-disposition", header)
  end

  def verify_token(conn, _) do
    if conn.method == "OPTIONS" do
      conn
    else
      path = normalize_path(conn.params["path"])
      token = conn.query_params["token"] || conn.body_params["token"]

      operation =
        case conn.method do
          "GET" -> "get"
          "PUT" -> "upload"
        end

      case Operately.Blobs.Tokens.validate(operation, path, token) do
        :ok -> conn
        {:error, _} -> send_invalid_token(conn)
      end
    end
  end

  defp send_invalid_token(conn) do
    json_response(conn, 401, %{message: "Invalid token"})
  end

  defp json_response(conn, status_code, data) do
    conn
    |> Plug.Conn.put_resp_content_type("application/json")
    |> Plug.Conn.send_resp(status_code, Jason.encode!(data))
    |> Plug.Conn.halt()
  end

  defp normalize_path(path) when is_list(path), do: Enum.join(path, "/")
  defp normalize_path(path), do: path
end
