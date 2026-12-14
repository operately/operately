defmodule OperatelyWeb.DesktopLinks do
  alias Operately.Companies
  alias OperatelyWeb.Endpoint

  @feature "desktop_links"
  @recipient_param "desktop_recipient"
  @salt "desktop notification recipient"
  @reserved ~w(accounts analytics api blobs cli-login desktop dev forgot-password join log_in log_out media oauth reset-password setup sign_up webhooks)

  def enabled_for?(nil), do: false

  def enabled_for?(account) do
    account
    |> Companies.list_companies()
    |> Enum.any?(&Companies.has_experimental_feature?(&1, @feature))
  end

  def destination(path) when is_binary(path) and byte_size(path) <= 4096 do
    with true <- String.valid?(path),
         false <- Regex.match?(~r/[\\\x00-\x20\x7f]/, path),
         {:ok, %URI{scheme: nil, host: nil, path: "/" <> _ = pathname}} <- URI.new(path),
         false <- String.starts_with?(pathname, "//"),
         false <- Regex.match?(~r/%(?:2f|5c|0[0-9a-f]|1[0-9a-f]|7f)/i, pathname),
         decoded <- URI.decode(pathname),
         [first | _] = segments <- String.split(decoded, "/") |> tl(),
         false <- first in @reserved or Enum.take(segments, 2) == ["admin", "api"] or Enum.any?(segments, &(&1 in [".", ".."])) do
      {:ok, path}
    else
      _ -> :error
    end
  end

  def destination(_), do: :error

  def recipient_token(account_id, path) do
    Phoenix.Token.encrypt(Endpoint, @salt, {account_id, destination_hash(path)}, max_age: :infinity)
  end

  def resolve(path, nil) do
    with {:ok, path} <- destination(path), do: {:ok, %{path: path, recipient_id: nil, recipient: nil}}
  end

  def resolve(path, token) do
    with {:ok, path} <- destination(path),
         {:ok, {recipient_id, hash}} <- decode(token),
         true <- hash == destination_hash(path) do
      {:ok, %{path: path, recipient_id: recipient_id, recipient: token}}
    else
      _ -> :error
    end
  end

  def recipient_id(nil), do: {:ok, nil}

  def recipient_id(token) do
    case decode(token) do
      {:ok, {id, _hash}} -> {:ok, id}
      _ -> :error
    end
  end

  def for_email(url, account_id) when is_binary(url) and is_binary(account_id) do
    with {:ok, %URI{} = uri} <- URI.new(url),
         true <- same_origin?(uri, URI.parse(Endpoint.url())),
         {:ok, path} <- destination(relative_url(uri)) do
      query = Enum.join(Enum.reject([uri.query, @recipient_param <> "=" <> recipient_token(account_id, path)], &(&1 in [nil, ""])), "&")
      URI.to_string(%{uri | query: query})
    else
      _ -> url
    end
  end

  def for_email(url, _account_id), do: url

  defp decode(token) when is_binary(token) and byte_size(token) <= 512 do
    Phoenix.Token.decrypt(Endpoint, @salt, token, max_age: :infinity)
  end

  defp decode(_token), do: :error

  defp destination_hash(path), do: :crypto.hash(:sha256, path)

  defp relative_url(uri), do: URI.to_string(%URI{path: uri.path || "/", query: uri.query, fragment: uri.fragment})

  defp same_origin?(left, right) do
    {left.scheme, left.host, left.port, left.userinfo} == {right.scheme, right.host, right.port, nil}
  end
end
