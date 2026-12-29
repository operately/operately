defmodule Operately.RuntimeConfigTest do
  use ExUnit.Case, async: false

  @variables ~w(
    POSTHOG_API_KEY OPERATELY_ANALYTICS_ENABLED OPERATELY_ANALYTICS_TOKEN OPERATELY_ANALYTICS_HOST
    OPERATELY_ANALYTICS_COOKIE_DOMAIN OPERATELY_HOST OPERATELY_URL_SCHEME OPERATELY_URL_PORT
    PORT DATABASE_URL SECRET_KEY_BASE CERT_AUTO_RENEW DB_TIMEOUT
    OPERATELY_IP_RATE_LIMIT_PER_MINUTE OPERATELY_ACCOUNT_RATE_LIMIT_PER_MINUTE
    OPERATELY_DISTINCT_FAILURE_LIMIT_PER_MINUTE OPERATELY_ADMIN_DENIAL_LIMIT_PER_5_MINUTES
    OPERATELY_INTERNAL_NETWORK_BLOCK_LIMIT_PER_5_MINUTES OPERATELY_TRUSTED_PROXIES
  )

  setup do
    previous = Map.new(@variables, &{&1, System.get_env(&1)})
    Enum.each(@variables, &System.delete_env/1)

    on_exit(fn ->
      Enum.each(previous, fn
        {key, nil} -> System.delete_env(key)
        {key, value} -> System.put_env(key, value)
      end)
    end)
  end

  test "rate limits keep the higher IP allowance for tests" do
    config = runtime_config()
    assert config[:endpoint_ip_rate_limit] == %{limit: 100_000, period_seconds: 60, keys: [:ip]}
    assert runtime_config(:dev)[:endpoint_ip_rate_limit].limit == 1_200
    assert config[:account_rate_limit] == %{limit: 300, period_seconds: 60}
    assert config[:distinct_failure_limit] == %{limit: 50, period_seconds: 60}
    assert config[:admin_denial_limit] == %{limit: 3, period_seconds: 300}
    assert config[:internal_network_block_limit] == %{limit: 2, period_seconds: 300}
    assert config[:trusted_proxies] == []
  end

  test "rate limit overrides preserve the IP key and normalize trusted proxies" do
    System.put_env(%{
      "OPERATELY_IP_RATE_LIMIT_PER_MINUTE" => "500",
      "OPERATELY_ACCOUNT_RATE_LIMIT_PER_MINUTE" => "100",
      "OPERATELY_DISTINCT_FAILURE_LIMIT_PER_MINUTE" => "25",
      "OPERATELY_ADMIN_DENIAL_LIMIT_PER_5_MINUTES" => "1",
      "OPERATELY_INTERNAL_NETWORK_BLOCK_LIMIT_PER_5_MINUTES" => "4",
      "OPERATELY_TRUSTED_PROXIES" => "::ffff:10.0.0.1, ::1"
    })

    config = runtime_config()
    assert config[:endpoint_ip_rate_limit] == %{limit: 500, period_seconds: 60, keys: [:ip]}
    assert config[:account_rate_limit] == %{limit: 100, period_seconds: 60}
    assert config[:distinct_failure_limit] == %{limit: 25, period_seconds: 60}
    assert config[:admin_denial_limit] == %{limit: 1, period_seconds: 300}
    assert config[:internal_network_block_limit] == %{limit: 4, period_seconds: 300}
    assert config[:trusted_proxies] == [{10, 0, 0, 1}, {0, 0, 0, 0, 0, 0, 0, 1}]
  end

  test "invalid rate limits and proxy addresses identify the setting at startup" do
    invalid_settings = %{
      "OPERATELY_IP_RATE_LIMIT_PER_MINUTE" => "0",
      "OPERATELY_ACCOUNT_RATE_LIMIT_PER_MINUTE" => "10s",
      "OPERATELY_DISTINCT_FAILURE_LIMIT_PER_MINUTE" => "-1",
      "OPERATELY_ADMIN_DENIAL_LIMIT_PER_5_MINUTES" => "0",
      "OPERATELY_INTERNAL_NETWORK_BLOCK_LIMIT_PER_5_MINUTES" => "0",
      "OPERATELY_TRUSTED_PROXIES" => "10.0.0.1,invalid"
    }

    for {key, value} <- invalid_settings do
      System.put_env(key, value)
      assert_raise RuntimeError, ~r/#{key}/, fn -> runtime_config() end
      System.delete_env(key)
    end
  end

  test "installations without a PostHog key stay disabled" do
    assert analytics_config()[:enabled] == false
    assert analytics_config()[:token] == nil

    System.put_env("POSTHOG_API_KEY", "  ")
    assert analytics_config()[:enabled] == false
  end

  test "the existing beacon key enables conversion tracking without new variables" do
    System.put_env("POSTHOG_API_KEY", "phc_existing_project")
    System.put_env("OPERATELY_HOST", "app.operately.com")
    config = runtime_config()

    assert config[:posthog_api_key] == "phc_existing_project"
    assert config[:conversion_analytics][:enabled] == true
    assert config[:conversion_analytics][:token] == "phc_existing_project"
    assert config[:conversion_analytics][:cookie_domain] == ".operately.com"
  end

  test "conversion tracking can be disabled without changing the beacon key" do
    System.put_env("POSTHOG_API_KEY", "phc_existing_project")
    System.put_env("OPERATELY_ANALYTICS_ENABLED", "false")
    config = runtime_config()

    assert config[:conversion_analytics][:enabled] == false
    assert config[:posthog_api_key] == "phc_existing_project"
  end

  test "explicit staging settings override defaults without changing beacons" do
    System.put_env(%{
      "POSTHOG_API_KEY" => "phc_existing_project",
      "OPERATELY_ANALYTICS_ENABLED" => "true",
      "OPERATELY_ANALYTICS_TOKEN" => "phc_staging_project",
      "OPERATELY_ANALYTICS_HOST" => "https://eu.i.posthog.com",
      "OPERATELY_ANALYTICS_COOKIE_DOMAIN" => ".example.com"
    })

    config = runtime_config()
    assert config[:posthog_api_key] == "phc_existing_project"
    assert config[:conversion_analytics][:enabled] == true
    assert config[:conversion_analytics][:token] == "phc_staging_project"
    assert config[:conversion_analytics][:host] == "https://eu.i.posthog.com"
    assert config[:conversion_analytics][:cookie_domain] == ".example.com"
  end

  test "a standalone analytics token requires explicit enablement" do
    System.put_env("OPERATELY_ANALYTICS_TOKEN", "phc_staging_project")
    assert analytics_config()[:enabled] == false

    System.put_env("OPERATELY_ANALYTICS_ENABLED", "true")
    assert analytics_config()[:enabled] == true
    assert analytics_config()[:token] == "phc_staging_project"
  end

  test "other installations do not inherit the production cookie domain" do
    System.put_env("POSTHOG_API_KEY", "phc_other_project")
    System.put_env("OPERATELY_HOST", "self-hosted.example.com")
    assert analytics_config()[:cookie_domain] == nil

    System.put_env("OPERATELY_HOST", "app.operately.com")
    System.put_env("OPERATELY_ANALYTICS_COOKIE_DOMAIN", "")
    assert analytics_config()[:cookie_domain] == ""
  end

  describe "production configuration" do
    setup do
      System.put_env(%{
        "DATABASE_URL" => "ecto://postgres:postgres@localhost/operately_test",
        "SECRET_KEY_BASE" => String.duplicate("a", 64),
        "OPERATELY_HOST" => "operately.example.com"
      })
    end

    test "the database timeout is only set when supplied" do
      refute Keyword.has_key?(runtime_config(:prod)[Operately.Repo], :timeout)

      System.put_env("DB_TIMEOUT", "0")
      repo = runtime_config(:prod)[Operately.Repo]
      assert repo[:timeout] == 0
      assert repo[:url] == System.fetch_env!("DATABASE_URL")

      System.put_env("DB_TIMEOUT", "5s")
      assert_raise ArgumentError, ~r/DB_TIMEOUT/, fn -> runtime_config(:prod) end
    end

    test "missing production secrets retain setup instructions" do
      System.delete_env("SECRET_KEY_BASE")
      assert_raise RuntimeError, ~r/SECRET_KEY_BASE.*mix phx.gen.secret/s, fn -> runtime_config(:prod) end

      System.delete_env("DATABASE_URL")
      assert_raise RuntimeError, ~r{DATABASE_URL.*ecto://}s, fn -> runtime_config(:prod) end
    end

    test "defaults to HTTPS on port 443" do
      assert endpoint_config()[:url] == [host: "operately.example.com", port: 443, scheme: "https"]
    end

    test "plain HTTP uses public port 80 independently of the internal listener" do
      System.put_env("OPERATELY_URL_SCHEME", "http")
      System.put_env("PORT", "4100")

      config = endpoint_config()
      assert config[:url] == [host: "operately.example.com", port: 80, scheme: "http"]
      assert config[:http][:port] == 4100
    end

    test "proxy HTTPS does not require managed certificates" do
      System.put_env("OPERATELY_URL_SCHEME", "https")
      System.put_env("CERT_AUTO_RENEW", "no")

      assert endpoint_config()[:url] == [host: "operately.example.com", port: 443, scheme: "https"]
      assert endpoint_config()[:http][:port] == 4000
    end

    test "Google redirects use the public URL when the proxy forwards over HTTP" do
      for {port, origin} <- [{"443", "https://operately.example.com"}, {"8443", "https://operately.example.com:8443"}] do
        System.put_env("OPERATELY_URL_PORT", port)
        config = Config.Reader.read!(Path.expand("../../config/runtime.exs", __DIR__), env: :prod)
        google = config[:ueberauth][Ueberauth][:providers][:google]

        conn =
          Plug.Test.conn(:get, "http://operately.example.com/accounts/auth/google")
          |> Map.put(:secret_key_base, OperatelyWeb.Endpoint.config(:secret_key_base))
          |> Plug.Conn.put_req_header("x-forwarded-proto", "https")
          |> Plug.Conn.fetch_query_params()
          |> Ueberauth.run_request(:google, google)

        [location] = Plug.Conn.get_resp_header(conn, "location")
        params = URI.decode_query(URI.parse(location).query)
        assert params["redirect_uri"] == origin <> "/accounts/auth/google/callback"
      end
    end

    test "supports custom public ports for HTTP and HTTPS" do
      for {scheme, port} <- [{"http", 8080}, {"https", 8443}] do
        System.put_env("OPERATELY_URL_SCHEME", scheme)
        System.put_env("OPERATELY_URL_PORT", to_string(port))

        assert endpoint_config()[:url] == [host: "operately.example.com", port: port, scheme: scheme]
        assert endpoint_config()[:http][:port] == 4000
      end
    end

    test "local media URLs use the configured public origin and valid tokens" do
      alias Operately.Blobs.{Blob, SignedUrls, Tokens}
      alias OperatelyWeb.Endpoint

      original_url = Endpoint.config(:url)
      on_exit(fn -> configure_endpoint_url(original_url) end)

      blob = %Blob{id: Ecto.UUID.generate(), company_id: Ecto.UUID.generate(), filename: "avatar.png", storage_type: :local}

      for {scheme, port, origin} <- [
            {"http", "80", "http://operately.example.com"},
            {"https", "443", "https://operately.example.com"},
            {"http", "8080", "http://operately.example.com:8080"},
            {"https", "8443", "https://operately.example.com:8443"}
          ] do
        System.put_env("OPERATELY_URL_SCHEME", scheme)
        System.put_env("OPERATELY_URL_PORT", port)
        configure_endpoint_url(endpoint_config()[:url])

        assert {:ok, upload_url} = SignedUrls.get_signed_upload_url(blob)
        assert {:ok, download_url} = SignedUrls.get_signed_get_url(blob, "inline")

        for {url, operation} <- [{upload_url, "upload"}, {download_url, "get"}] do
          assert String.starts_with?(url, "#{origin}/media/#{Blob.path(blob)}?")
          token = url |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query() |> Map.fetch!("token")
          assert :ok = Tokens.validate(operation, Blob.path(blob), token)
        end
      end
    end
  end

  defp configure_endpoint_url(url) do
    config = Application.fetch_env!(:operately, OperatelyWeb.Endpoint) |> Keyword.put(:url, url)
    OperatelyWeb.Endpoint.config_change([{OperatelyWeb.Endpoint, config}], [])
  end

  defp endpoint_config, do: runtime_config(:prod)[OperatelyWeb.Endpoint]
  defp analytics_config, do: runtime_config()[:conversion_analytics]

  defp runtime_config(env \\ :test) do
    Config.Reader.read!(Path.expand("../../config/runtime.exs", __DIR__), env: env)[:operately]
  end
end
