import Config

alias Operately.Env

# A return path can contain the private invitation URL after sign-in.
config :phoenix, :filter_parameters, ["password", "token", "redirect_to"]

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/operately start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :operately, OperatelyWeb.Endpoint, server: true
end

config :operately, :trusted_proxies, Env.ip_list!("OPERATELY_TRUSTED_PROXIES")

config :operately, :demo_builder_allowed, System.get_env("OPERATELY_DEMO_BUILDER_ALLOWED") == "true"
config :operately, :blob_token_secret_key, System.get_env("OPERATELY_BLOB_TOKEN_SECRET_KEY")
config :operately, :js_sentry_enabled, System.get_env("OPERATELY_JS_SENTRY_ENABLED") == "true"
config :operately, :js_sentry_dsn, System.get_env("OPERATELY_JS_SENTRY_DSN")
config :operately, :storage_type, System.get_env("OPERATELY_STORAGE_TYPE", "local")
config :operately, :billing_enabled, System.get_env("OPERATELY_BILLING_ENABLED", "false") == "true"
config :operately, :polar_access_token, System.get_env("POLAR_ACCESS_TOKEN")
config :operately, :polar_webhook_secret, System.get_env("POLAR_WEBHOOK_SECRET")

config :operately, :beacon_enabled, System.get_env("OPERATELY_BEACON_ENABLED", "false") == "true"
config :operately, :beacon_collector_enabled, System.get_env("OPERATELY_BEACON_COLLECTOR_ENABLED", "false") == "true"
config :operately, :posthog_api_key, System.get_env("POSTHOG_API_KEY")

# OpenTelemetry (traces and metrics) is off unless an OTLP endpoint is configured,
# for example the OpenTelemetry Collector at http://otel-collector:4318.
# The SDK also reads the standard OTEL_* variables: OTEL_SERVICE_NAME,
# OTEL_RESOURCE_ATTRIBUTES, OTEL_TRACES_SAMPLER and OTEL_TRACES_SAMPLER_ARG.
otel_endpoint = System.get_env("OTEL_EXPORTER_OTLP_ENDPOINT", "")
otel_enabled = String.trim(otel_endpoint) != ""

config :operately, :otel_enabled, otel_enabled

if otel_enabled do
  config :opentelemetry,
    traces_exporter: :otlp,
    # Keep 10% of the traces unless OTEL_TRACES_SAMPLER says otherwise.
    sampler: {:parent_based, %{root: {:trace_id_ratio_based, 0.1}}}

  config :opentelemetry_exporter,
    otlp_protocol: :http_protobuf,
    otlp_endpoint: String.trim(otel_endpoint)

  config :opentelemetry_experimental,
    views: Operately.Observability.Metrics.views(),
    readers: [
      %{
        module: :otel_metric_reader,
        config: %{
          export_interval_ms: Env.integer!("OTEL_METRIC_EXPORT_INTERVAL", 60_000),
          exporter: {:otel_exporter_metrics_otlp, %{}}
        }
      }
    ]
else
  config :opentelemetry, traces_exporter: :none
  config :opentelemetry_experimental, readers: []
end

# Reuse the beacon project's key; installations without one remain disabled by default.
posthog_api_key = System.get_env("POSTHOG_API_KEY")
analytics_enabled_by_default = String.trim(posthog_api_key || "") != ""
analytics_cookie_domain = if System.get_env("OPERATELY_HOST") == "app.operately.com", do: ".operately.com"

config :operately, :conversion_analytics,
  enabled: System.get_env("OPERATELY_ANALYTICS_ENABLED", to_string(analytics_enabled_by_default)) == "true",
  token: System.get_env("OPERATELY_ANALYTICS_TOKEN", posthog_api_key),
  host: System.get_env("OPERATELY_ANALYTICS_HOST", "https://us.i.posthog.com"),
  cookie_domain: System.get_env("OPERATELY_ANALYTICS_COOKIE_DOMAIN", analytics_cookie_domain)

# Backend Sentry uses the same DSN as the frontend (OPERATELY_JS_SENTRY_*).
dsn = Operately.Sentry.configured_dsn()

if dsn do
  env = config_env()

  config :sentry,
    dsn: dsn,
    environment_name: env,
    enable_source_code_context: true,
    root_source_code_paths: [File.cwd!()],
    tags: %{
      env: "#{env}"
    },
    included_environments: [:dev, :prod]
end

config :operately, :allow_login_with_email, System.get_env("ALLOW_LOGIN_WITH_EMAIL", "no") == "yes"
config :operately, :allow_signup_with_email, System.get_env("ALLOW_SIGNUP_WITH_EMAIL", "no") == "yes"
config :operately, :require_email_verification, System.get_env("REQUIRE_EMAIL_VERIFICATION", "no") == "yes"

config :operately, :allow_login_with_google, System.get_env("ALLOW_LOGIN_WITH_GOOGLE", "no") == "yes"
config :operately, :allow_signup_with_google, System.get_env("ALLOW_SIGNUP_WITH_GOOGLE", "no") == "yes"

config :operately, :send_onboarding_emails, System.get_env("SEND_ONBOARDING_EMAILS", "no") == "yes"

config :operately, :send_company_creation_notifications, System.get_env("SEND_COMPANY_CREATION_NOTIFICATIONS", "no") == "yes"
config :operately, :company_creation_notification_webhook_url, System.get_env("COMPANY_CREATION_NOTIFICATION_WEBHOOK_URL")

config :operately, Operately.CompanyTransfers.Package.Limits,
  max_json_size_bytes: Env.integer!("OPERATELY_MAX_JSON_SIZE_BYTES", 50 * 1024 * 1024),
  max_zip_size_bytes: Env.integer!("OPERATELY_MAX_ZIP_SIZE_BYTES", 1024 * 1024 * 1024),
  max_extracted_file_size_bytes: Env.integer!("OPERATELY_MAX_EXTRACTED_FILE_SIZE_BYTES", 100 * 1024 * 1024),
  max_files_count: Env.integer!("OPERATELY_MAX_FILES_COUNT", 10_000),
  max_rows_count: Env.integer!("OPERATELY_MAX_ROWS_COUNT", 1_000_000),
  max_tables_count: Env.integer!("OPERATELY_MAX_TABLES_COUNT", 200)

if config_env() in [:dev, :test] do
  config :operately, Operately.Repo,
    username: System.get_env("DB_USERNAME"),
    password: System.get_env("DB_PASSWORD"),
    hostname: System.get_env("DB_HOST")
end

if config_env() == :test do
  ci = System.get_env("CI")

  config :operately, Operately.Repo,
    pool_size: if(ci, do: 30, else: 10),
    queue_target: if(ci, do: 10_000, else: 5_000),
    queue_interval: if(ci, do: 2_000, else: 1_000),
    timeout: if(ci, do: 30_000, else: 15_000),
    ownership_timeout: if(ci, do: 30_000, else: 10_000)
end

if config_env() == :dev do
  public_port = Env.integer!("PORT_OFFSET", 4000)
  public_host = System.get_env("OPERATELY_DEV_HOST") || "localhost"

  config :operately, OperatelyWeb.Endpoint,
    url: [host: public_host, port: public_port, scheme: "http"]
end

# Use the public origin for Google sign-in even when a proxy forwards requests over HTTP.
public_url =
  if config_env() == :prod do
    host = Env.required!("OPERATELY_HOST")
    scheme = System.get_env("OPERATELY_URL_SCHEME") || "https"
    default_port = if scheme == "https", do: 443, else: 80
    port = Env.integer!("OPERATELY_URL_PORT", default_port)

    %URI{host: host, port: port, scheme: scheme}
  end

google_callback_url = if public_url, do: URI.to_string(%{public_url | path: "/accounts/auth/google/callback"})

config :ueberauth, Ueberauth,
  base_path: "/accounts/auth",
  providers: [
    google: {Ueberauth.Strategy.Google, [default_scope: "email profile", uid_field: :email, callback_url: google_callback_url]}
  ]

if config_env() == :prod do
  config :operately, Operately.Repo,
    url: Env.required!("DATABASE_URL", "For example: ecto://USER:PASS@HOST/DATABASE"),
    pool_size: Env.integer!("POOL_SIZE", 20),
    socket_options: if(System.get_env("ECTO_IPV6") in ~w(true 1), do: [:inet6], else: [])

  if timeout = Env.integer!("DB_TIMEOUT", nil) do
    config :operately, Operately.Repo, timeout: timeout
  end

  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base = Env.required!("SECRET_KEY_BASE", "You can generate one by calling: mix phx.gen.secret")
  port = Env.integer!("PORT", 4000)

  config :operately, OperatelyWeb.Endpoint,
    url: [host: public_url.host, port: public_url.port, scheme: public_url.scheme],
    http: [
      # Enable IPv6 and bind on all interfaces.
      # Set it to  {0, 0, 0, 0, 0, 0, 0, 1} for local network only access.
      # See the documentation on https://hexdocs.pm/plug_cowboy/Plug.Cowboy.html
      # for details about using IPv6 vs IPv4 and loopback vs public addresses.
      ip: {0, 0, 0, 0, 0, 0, 0, 0},
      port: port
    ],
    https: [
      port: 4001
    ],
    secret_key_base: secret_key_base

  config :operately, notification_email: System.get_env("NOTIFICATION_EMAIL")

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :operately, OperatelyWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://hexdocs.pm/plug/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your endpoint, ensuring
  # no data is ever sent via http, always redirecting to https:
  #
  #     config :operately, OperatelyWeb.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.
end
