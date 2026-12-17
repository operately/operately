defmodule Operately.MixProject do
  use Mix.Project

  def project do
    [
      app: :operately,
      version: "0.1.0",
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      aliases: aliases(),
      deps: deps(),
      dialyzer: dialyzer(),
      listeners: [Phoenix.CodeReloader],
      releases: releases()
    ]
  end

  # Configuration for the OTP application.
  #
  # Type `mix help compile.app` for more information.
  def application do
    [
      mod: {Operately.Application, []},
      extra_applications: [:logger, :runtime_tools]
    ]
  end

  # Specifies which paths to compile per environment.
  defp elixirc_paths(:test), do: ["lib", "test/support", "test/operately_web/api", "ee/lib", "ee/test"]
  defp elixirc_paths(_), do: ["lib", "ee/lib"]

  # Specifies your project dependencies.
  #
  # Type `mix help deps` for examples and options.
  defp deps do
    [
      {:bcrypt_elixir, "~> 4.0"},
      {:phoenix, "~> 1.8.17"},
      {:phoenix_ecto, "~> 4.7.0"},
      {:ecto, "~> 3.13", override: true},
      {:ecto_sql, "~> 3.13"},
      {:postgrex, "~> 0.23.0"},
      {:phoenix_html, "~> 4.1"},
      {:phoenix_view, "~> 2.0"},
      {:phoenix_live_view, "~> 1.2.14"},
      {:finch, "~> 0.21"},
      {:telemetry_metrics, "~> 1.0"},
      {:telemetry_poller, "~> 1.1"},
      {:jason, "~> 1.4"},
      {:plug, "~> 1.20.4"},
      {:plug_cowboy, "~> 2.8"},
      {:ueberauth, "~> 0.10"},
      {:ueberauth_google, "~> 0.12"},
      {:ueberauth_oidcc, "~> 0.4.2"},
      {:oidcc, "~> 3.9"},
      {:inflex, "~> 2.1.0"},
      {:ex_aws, "~> 2.8"},
      {:ex_aws_s3, "~> 2.5"},
      {:custom_base, "~> 0.2"},
      {:oban, "~> 2.14"},
      {:site_encrypt, "~> 0.7.0"},
      {:hackney, "~> 4.5", override: true},
      {:sweet_xml, "~> 0.7"},
      {:mint, "~> 1.10"},
      {:hpax, "~> 1.1.0"},
      {:req, "~> 0.7.5"},
      {:tesla, "~> 1.18"},
      {:telemetry_metrics_statsd, "~> 0.7.0"},
      {:sentry, "~> 14.0"},

      # OpenTelemetry: traces and metrics, sent to the OpenTelemetry Collector.
      # Metrics live in the *_experimental packages, the metrics API is not stable yet.
      {:opentelemetry_api, "~> 1.5"},
      {:opentelemetry, "~> 1.7"},
      {:opentelemetry_exporter, "~> 1.11"},
      {:opentelemetry_api_experimental, "~> 0.6"},
      {:opentelemetry_experimental, "~> 0.6"},
      {:opentelemetry_cowboy, "~> 1.0"},
      {:opentelemetry_phoenix, "~> 2.0"},
      {:opentelemetry_ecto, "~> 1.2"},
      {:opentelemetry_oban, "~> 1.2"},
      {:swoosh, "~> 1.31.1"},
      {:gen_smtp, "~> 1.1"},
      {:gettext, "~> 1.0"},
      {:earmark_parser, "~> 1.4"},
      {:html_entities, "~> 0.5"},

      # only in dev
      {:phoenix_live_reload, "~> 1.5", only: :dev},
      {:tailwind, "~> 0.5.1", runtime: Mix.env() == :dev},

      # only in tests
      {:wallaby, "~> 0.31.0", runtime: false, only: :test},
      {:junit_formatter, "~> 3.1", only: [:test]},
      {:floki, ">= 0.36.0", only: :test},
      {:mock, "~> 0.3.0", only: :test},

      # only in dev/test
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false}
    ]
  end

  # The OpenTelemetry SDK must not take the node down if it crashes, so it is
  # started as a temporary application in the release.
  defp releases do
    [
      operately: [
        applications: [
          opentelemetry_exporter: :permanent,
          opentelemetry: :temporary,
          opentelemetry_experimental: :temporary
        ]
      ]
    ]
  end

  defp dialyzer do
    [
      plt_file: {:no_warn, "priv/plts/project.plt"},
      plt_add_apps: [:mix, :ex_unit, :wallaby]
    ]
  end

  # Aliases are shortcuts or tasks specific to the current project.
  # For example, to install project dependencies and perform other setup tasks, run:
  #
  #     $ mix setup
  #
  # See the documentation for `Mix` for more info on aliases.
  defp aliases do
    [
      setup: ["deps.get", "ecto.setup", "assets.setup", "assets.build"],
      "ecto.setup": ["ecto.create", "ecto.migrate"],
      "ecto.reset": ["ecto.drop", "ecto.setup"],
      test: ["ecto.create --quiet", "ecto.migrate --quiet", "compile --warnings-as-errors", "test"],
      "assets.setup": ["cmd npm install"],
      "assets.build": ["tailwind default"],
      "assets.deploy": ["tailwind default --minify", "phx.digest"]
    ]
  end
end
