defmodule Operately.Mcp.ClientMetadata.SafeUrlTest do
  use ExUnit.Case, async: false

  alias Operately.Mcp.ClientMetadata.SafeUrl

  @client_id "https://client.example.com/oauth/client.json"

  setup do
    previous_lookup = Application.get_env(:operately, :mcp_cimd_dns_lookup)

    on_exit(fn ->
      Application.put_env(:operately, :mcp_cimd_dns_lookup, previous_lookup)
    end)

    %{previous_lookup: previous_lookup}
  end

  test "accepts a public https metadata url", %{previous_lookup: _} do
    Application.put_env(:operately, :mcp_cimd_dns_lookup, fn _host ->
      {:ok, {:hostent, ~c"client.example.com", [], :inet, 4, [{93, 184, 216, 34}]}}
    end)

    assert :ok = SafeUrl.validate(@client_id)
  end

  test "rejects http urls" do
    assert {:error, :unsafe_url} = SafeUrl.validate("http://client.example.com/oauth/client.json")
  end

  test "rejects localhost hostnames" do
    assert {:error, :internal_network_blocked} = SafeUrl.validate("https://localhost/oauth/client.json")
  end

  test "rejects literal private ip hosts" do
    assert {:error, :internal_network_blocked} = SafeUrl.validate("https://127.0.0.1/oauth/client.json")
    assert {:error, :internal_network_blocked} = SafeUrl.validate("https://10.0.0.1/oauth/client.json")
    assert {:error, :internal_network_blocked} = SafeUrl.validate("https://192.168.1.1/oauth/client.json")
  end

  test "recognizes private destinations even when the port is also invalid" do
    assert {:error, :internal_network_blocked} = SafeUrl.validate("https://localhost:8443/client.json")
    assert {:error, :internal_network_blocked} = SafeUrl.validate("https://10.0.0.1:8443/client.json")
  end

  test "recognizes private IPv6 and IPv4-mapped addresses without a DNS lookup" do
    Application.put_env(:operately, :mcp_cimd_dns_lookup, fn _host -> flunk("unexpected DNS lookup") end)

    for ip <- ["::1", "fc00::1", "fd00::1", "fe80::1", "::ffff:10.0.0.1"] do
      assert {:error, :internal_network_blocked} = SafeUrl.validate("https://[#{ip}]/client.json")
    end
  end

  test "rejects non-default https ports" do
    assert {:error, :unsafe_url} = SafeUrl.validate("https://client.example.com:8443/oauth/client.json")
  end

  test "rejects hostnames that resolve to private addresses" do
    Application.put_env(:operately, :mcp_cimd_dns_lookup, fn _host ->
      {:ok, {:hostent, ~c"client.example.com", [], :inet, 4, [{127, 0, 0, 1}]}}
    end)

    assert {:error, :internal_network_blocked} = SafeUrl.validate(@client_id)
  end
end
