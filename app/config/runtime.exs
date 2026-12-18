import Config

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
          export_interval_ms: String.to_integer(System.get_env("OTEL_METRIC_EXPORT_INTERVAL", "60000")),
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

oidc_issuer_url = System.get_env("OIDC_ISSUER_URL")

config :operately, :oidc_issuer_url, oidc_issuer_url
config :operately, :oidc_client_id, System.get_env("OIDC_CLIENT_ID")
config :operately, :oidc_provider_name, System.get_env("OIDC_PROVIDER_NAME", "SSO")
config :operately, :allow_login_with_oidc, System.get_env("ALLOW_LOGIN_WITH_OIDC", "no") == "yes"
config :operately, :allow_signup_with_oidc, System.get_env("ALLOW_SIGNUP_WITH_OIDC", "no") == "yes"
config :operately, :oidc_require_verified_email, System.get_env("OIDC_REQUIRE_VERIFIED_EMAIL", "yes") != "no"

# The issuer worker starts whenever an issuer is configured; whether OIDC login
# is offered is decided at request time by Operately.Oidc.Config.enabled?/0.
if oidc_issuer_url not in [nil, ""] do
  # oidcc refuses plain-http userinfo and end_session endpoints, and requires a
  # scopes_supported list that mock providers often leave out. Relax both only
  # for an http:// issuer outside prod (a local or test provider); in prod an
  # http:// issuer keeps failing to load.
  oidc_issuer = %{name: :operately_oidc, issuer: oidc_issuer_url}

  oidc_issuer =
    if config_env() != :prod and String.starts_with?(oidc_issuer_url, "http://") do
      quirks = %{allow_unsafe_http: true, document_overrides: %{"scopes_supported" => ["openid", "email", "profile"]}}
      Map.put(oidc_issuer, :provider_configuration_opts, %{quirks: quirks})
    else
      oidc_issuer
    end

  config :ueberauth_oidcc, :issuers, [oidc_issuer]

  oidc_provider =
    [
      client_id: System.get_env("OIDC_CLIENT_ID"),
      client_secret: System.get_env("OIDC_CLIENT_SECRET"),
      scopes: ["openid", "email", "profile"],
      userinfo: true
    ] ++
      case System.get_env("OPERATELY_HOST") do
        host when host in [nil, ""] -> []
        host -> [redirect_uri: "#{System.get_env("OPERATELY_URL_SCHEME") || "https"}://#{host}/accounts/auth/oidc/callback"]
      end

  config :ueberauth_oidcc, :providers, oidc: oidc_provider
end

config :operately, :send_onboarding_emails, System.get_env("SEND_ONBOARDING_EMAILS", "no") == "yes"
config :operately, :sendgrid_saas_onboarding_list_id, System.get_env("SENDGRID_SAAS_ONBOARDING_LIST_ID")

config :operately, :send_company_creation_notifications, System.get_env("SEND_COMPANY_CREATION_NOTIFICATIONS", "no") == "yes"
config :operately, :company_creation_notification_webhook_url, System.get_env("COMPANY_CREATION_NOTIFICATION_WEBHOOK_URL")

config :operately, Operately.CompanyTransfers.Package.Limits,
  max_json_size_bytes: String.to_integer(System.get_env("OPERATELY_MAX_JSON_SIZE_BYTES") || "#{50 * 1024 * 1024}"),
  max_zip_size_bytes: String.to_integer(System.get_env("OPERATELY_MAX_ZIP_SIZE_BYTES") || "#{1024 * 1024 * 1024}"),
  max_extracted_file_size_bytes: String.to_integer(System.get_env("OPERATELY_MAX_EXTRACTED_FILE_SIZE_BYTES") || "#{100 * 1024 * 1024}"),
  max_files_count: String.to_integer(System.get_env("OPERATELY_MAX_FILES_COUNT") || "10000"),
  max_rows_count: String.to_integer(System.get_env("OPERATELY_MAX_ROWS_COUNT") || "1000000"),
  max_tables_count: String.to_integer(System.get_env("OPERATELY_MAX_TABLES_COUNT") || "200")

if config_env() == :dev do
  public_port = String.to_integer(System.get_env("PORT_OFFSET") || "4000")
  public_host = System.get_env("OPERATELY_DEV_HOST") || "localhost"

  config :operately, OperatelyWeb.Endpoint,
    url: [host: public_host, port: public_port, scheme: "http"]
end

if config_env() == :prod do
  database_url =
    System.get_env("DATABASE_URL") ||
      raise """
      environment variable DATABASE_URL is missing.
      For example: ecto://USER:PASS@HOST/DATABASE
      """

  maybe_ipv6 = if System.get_env("ECTO_IPV6") in ~w(true 1), do: [:inet6], else: []

  repo_config = [
    # ssl: true,
    url: database_url,
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "20"),
    socket_options: maybe_ipv6
  ]

  repo_config =
    case System.get_env("DB_TIMEOUT") do
      nil -> repo_config
      timeout -> Keyword.put(repo_config, :timeout, String.to_integer(timeout))
    end

  config :operately, Operately.Repo, repo_config

  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  host = System.get_env("OPERATELY_HOST")
  port = String.to_integer(System.get_env("PORT") || "4000")
  scheme = System.get_env("OPERATELY_URL_SCHEME") || "https"

  # The public URL can differ from the internal listener behind Docker or a proxy.
  default_url_port = if scheme == "https", do: "443", else: "80"

  url_port = String.to_integer(System.get_env("OPERATELY_URL_PORT", default_url_port))

  if host == nil do
    raise """
    environment variable OPERATELY_HOST is missing.
    """
  end

  config :operately, OperatelyWeb.Endpoint,
    url: [host: host, port: url_port, scheme: scheme],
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
