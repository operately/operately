defmodule Operately.Env do
  @moduledoc "Reads and validates environment variables at startup."

  def required!(name, hint \\ nil) do
    case System.get_env(name) do
      nil ->
        message = "environment variable #{name} is missing."
        raise if(hint, do: "#{message}\n#{hint}\n", else: message)

      value ->
        value
    end
  end

  def integer!(name, default) do
    case System.get_env(name) do
      nil -> default
      value -> String.to_integer(value)
    end
  rescue
    ArgumentError -> raise ArgumentError, "#{name} must be an integer"
  end

  def positive_integer!(name, default) do
    case Integer.parse(System.get_env(name, to_string(default))) do
      {value, ""} when value > 0 -> value
      _ -> raise "#{name} must be a positive integer"
    end
  end

  def rate_limit!(name, default, opts \\ []) do
    opts
    |> Map.new()
    |> Map.put_new(:period_seconds, 60)
    |> Map.put(:limit, positive_integer!(name, default))
  end

  def ip_list!(name) do
    System.get_env(name, "")
    |> String.split(",", trim: true)
    |> Enum.map(fn address ->
      case OperatelyWeb.Plugs.IpRateLimit.parse_ip(address) do
        {:ok, ip} -> ip
        _ -> raise "#{name} must be a comma-separated list of IP addresses"
      end
    end)
  end
end
