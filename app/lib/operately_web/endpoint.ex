defmodule OperatelyWeb.Endpoint do
  use Sentry.PlugCapture
  use SiteEncrypt.Phoenix.Endpoint, otp_app: :operately

  # Phoenix dispatches subscription WebSocket handshakes before ordinary
  # endpoint plugs. Check the IP once, before either dispatch or body parsing.
  def call(conn, opts) do
    case OperatelyWeb.Plugs.IpRateLimit.call(conn, []) do
      %{halted: true} = conn -> conn
      conn -> super(conn, opts)
    end
  end

  # Allow running wallaby tests in parallel
  if sandbox = Application.compile_env(:operately, :sandbox) do
    IO.puts("Using sandbox: #{inspect(sandbox)}")
    plug Phoenix.Ecto.SQL.Sandbox, sandbox: sandbox
  end

  # The session will be stored in the cookie and signed,
  # this means its contents can be read but not tampered with.
  # Set :encryption_salt if you would also like to encrypt it.
  @session_options [
    store: :cookie,
    key: "_operately_key",
    signing_salt: "ZnZTfVXw",
    same_site: "Lax"
  ]

  socket "/live", Phoenix.LiveView.Socket, websocket: [connect_info: [:user_agent, session: @session_options]]

  socket "/api/v2/subscriptions", OperatelyWeb.ApiSocket, websocket: true, longpoll: false

  # Serve at "/" the static files from "priv/static" directory.
  #
  # You should set gzip to true if you are running phx.digest
  # when deploying your static files in production.
  plug Plug.Static,
    at: "/",
    from: :operately,
    gzip: false,
    only: OperatelyWeb.static_paths()

  # Code reloading can be explicitly enabled under the
  # :code_reloader configuration of your endpoint.
  if code_reloading? do
    socket "/phoenix/live_reload/socket", Phoenix.LiveReloader.Socket
    plug Phoenix.LiveReloader
    plug :dev_checks

    defp dev_checks(conn, _) do
      OperatelyWeb.DevChecks.run(conn, &reload_and_check_repo/1)
    rescue
      # A socket can trigger a reload while the checks module itself is being compiled.
      error in UndefinedFunctionError ->
        case error do
          %{module: OperatelyWeb.DevChecks, function: :run, arity: 2} -> reload_and_check_repo(conn)
          _ -> reraise error, __STACKTRACE__
        end
    end

    defp reload_and_check_repo(conn) do
      conn = Phoenix.CodeReloader.call(conn, Phoenix.CodeReloader.init([]))

      if conn.halted do
        conn
      else
        Phoenix.Ecto.CheckRepoStatus.call(conn, Phoenix.Ecto.CheckRepoStatus.init(otp_app: :operately))
      end
    end
  end

  plug Plug.RequestId
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]
  plug OperatelyWeb.Plugs.HttpsRedirect

  # Local uploads stream to disk. S3 uploads bypass this endpoint.
  plug Plug.Parsers,
    parsers: [:urlencoded, {:multipart, length: 1_000_000, file_length: 256_000_000}, :json],
    pass: ["*/*"],
    json_decoder: Phoenix.json_library(),
    body_reader: {OperatelyWeb.RawBodyReader, :read_body, []},
    length: 256_000_000

  plug Plug.MethodOverride
  plug Plug.Head
  plug Plug.Session, @session_options
  plug Sentry.PlugContext

  plug OperatelyWeb.Logger
  plug :put_version_header
  plug :send_missing_asset_response

  if Application.compile_env(:operately, :dev_routes) do
    plug :debug

    defp debug(conn, _) do
      Plug.Conn.register_before_send(conn, fn conn ->
        body = inspect(conn.resp_body)

        if String.contains?(body, "error") do
          IO.inspect(body, label: "API ERROR")
        end

        conn
      end)
    end
  end

  plug OperatelyWeb.Plugs.DatabaseErrorBoundary

  alias OperatelyWeb.Certification, as: Cert

  @impl SiteEncrypt
  def certification do
    Cert.verify_config_presence()

    SiteEncrypt.configure(
      mode: Cert.mode(),
      client: :native,
      domains: [Cert.domain()],
      emails: Cert.emails(),
      db_folder: Cert.folder(),
      directory_url: Cert.directory_url()
    )
  end

  defp put_version_header(conn, _opts) do
    Plug.Conn.put_resp_header(conn, "x-operately-version", Operately.version())
  end

  defp send_missing_asset_response(%Plug.Conn{method: "GET", path_info: ["assets" | _]} = conn, _opts) do
    conn
    |> Plug.Conn.put_resp_header("cache-control", "no-store")
    |> Plug.Conn.send_resp(404, "")
    |> Plug.Conn.halt()
  end

  defp send_missing_asset_response(conn, _opts), do: conn
end
