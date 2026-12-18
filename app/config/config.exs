# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :operately,
  ecto_repos: [Operately.Repo],
  generators: [binary_id: true],
  mcp_oauth_clients: [],
  mcp_cimd_fetch_timeout_ms: 5_000,
  mcp_cimd_max_response_bytes: 32_768,
  mcp_cimd_cache_ttl_seconds: 86_400,
  mcp_cimd_cache_max_age_cap_seconds: 604_800,
  mcp_rate_limits_enabled: true,
  mcp_rate_limits: %{
    oauth_authorize: %{limit: 30, period_seconds: 60, keys: [:ip]},
    oauth_token: %{limit: 60, period_seconds: 60, keys: [:ip, :client_id]},
    oauth_register: %{limit: 30, period_seconds: 60, keys: [:ip]},
    cimd_fetch_url: %{limit: 10, period_seconds: 60, keys: [:client_id]},
    tools_call: %{limit: 240, period_seconds: 60, keys: [:grant_id]}
  }

# Configures the endpoint
config :operately, OperatelyWeb.Endpoint,
  url: [host: "localhost"],
  render_errors: [
    formats: [html: OperatelyWeb.ErrorHTML, json: OperatelyWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: Operately.PubSub,
  live_view: [signing_salt: "id39WNH9"]

config :swoosh, :api_client, Finch

# Configure tailwind (the version is required)
# Use the npm-managed CLI so Docker/CI never downloads the standalone binary from GitHub
# via Mix's Erlang HTTP client (which fails with :socket_closed_remotely).
config :tailwind,
  version: "3.4.17",
  path: Path.expand("../node_modules/.bin/tailwindcss", __DIR__),
  default: [
    args: ~w(
      --config=tailwind.config.js
      --input=css/app.css
      --output=../priv/static/assets/app.css
    ),
    cd: Path.expand("../assets", __DIR__)
  ]

# Configures Elixir's Logger
config :logger, :console,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# disable Phoenix logger, as we use our own logger
config :phoenix, :logger, false

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

config :operately, OperatelyWeb.Gettext,
  default_locale: "en",
  allowed_locales: ~w(en pt_BR de ru fr es)

config :ueberauth, Ueberauth,
  base_path: "/accounts/auth",
  providers: [
    google:
      {Ueberauth.Strategy.Google,
       [
         default_scope: "email profile"
       ]},
    oidc: {Ueberauth.Strategy.Oidcc, [issuer: :operately_oidc]}
  ]

config :ueberauth, Ueberauth.Strategy.Google.OAuth,
  client_id: {System, :get_env, ["GOOGLE_LOGIN_CLIENT_ID"]},
  client_secret: {System, :get_env, ["GOOGLE_LOGIN_CLIENT_SECRET"]}

config :operately, :restrict_entry, true

config :operately, Oban,
  repo: Operately.Repo,
  plugins: [
    {Oban.Plugins.Pruner, max_age: 300},
    {Oban.Plugins.Cron,
     crontab: [
       {"@reboot", Operately.Search.BootstrapWorker},
       {"0 8 * * *", OperatelyEmail.Cron.DailySummary},
       {"0 8 * * *", OperatelyEmail.Cron.Assignments},
       {"0 2 * * *", Operately.Beacon.Cron},
       {"0 3 * * *", Operately.Billing.ReconcileAccessStateWorker}
     ]}
  ],
  queues: [
    default: 10,
    mailer: 10,
    analytics: 5,
    search_maintenance: 1
  ]

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
