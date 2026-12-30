defmodule OperatelyWeb.DesktopLinks do
  alias Operately.Companies
  alias OperatelyWeb.Endpoint

  @feature "desktop_links"
  @recipient_param "r"
  @version 1
  @legacy_salt "desktop notification recipient"
  @sign_in_salt "desktop sign-in recipient"
  @sign_in_max_age 15 * 60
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
    nonce = :crypto.strong_rand_bytes(12)
    {ciphertext, tag} = :crypto.crypto_one_time_aead(:aes_256_gcm, recipient_key(), nonce, Ecto.UUID.dump!(account_id), path, true)

    Base.url_encode64(<<@version, nonce::binary, ciphertext::binary, tag::binary>>, padding: false)
  end

  def resolve(path, nil) do
    with {:ok, path} <- destination(path), do: {:ok, %{path: path, recipient_id: nil, recipient: nil}}
  end

  def resolve(path, token) do
    with {:ok, path} <- destination(path),
         {:ok, recipient_id} <- decode_recipient(token, path) do
      {:ok, %{path: path, recipient_id: recipient_id, recipient: token}}
    end
  end

  # Browser approval only receives the challenge, so it cannot verify the path-bound email token.
  def sign_in_token(recipient_id, challenge) do
    Phoenix.Token.encrypt(Endpoint, @sign_in_salt, {recipient_id, challenge}, max_age: @sign_in_max_age)
  end

  def sign_in_recipient(nil, _challenge), do: {:ok, nil}

  def sign_in_recipient(token, challenge) when is_binary(token) and byte_size(token) <= 512 do
    case Phoenix.Token.decrypt(Endpoint, @sign_in_salt, token, max_age: @sign_in_max_age) do
      {:ok, {id, ^challenge}} -> {:ok, id}
      _ -> :error
    end
  end

  def sign_in_recipient(_token, _challenge), do: :error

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

  defp decode_recipient(<<token::binary-size(60)>>, path) do
    with {:ok, <<@version, nonce::binary-size(12), ciphertext::binary-size(16), tag::binary-size(16)>>} <- Base.url_decode64(token, padding: false),
         <<uuid::binary-size(16)>> <- :crypto.crypto_one_time_aead(:aes_256_gcm, recipient_key(), nonce, ciphertext, path, tag, false) do
      Ecto.UUID.load(uuid)
    else
      _ -> :error
    end
  end

  defp decode_recipient(token, path) when is_binary(token) and byte_size(token) <= 512 do
    case Phoenix.Token.decrypt(Endpoint, @legacy_salt, token, max_age: :infinity) do
      {:ok, {id, hash}} -> if hash == :crypto.hash(:sha256, path), do: {:ok, id}, else: :error
      _ -> :error
    end
  end

  defp decode_recipient(_token, _path), do: :error

  defp recipient_key do
    Plug.Crypto.KeyGenerator.generate(Endpoint.config(:secret_key_base), "desktop notification recipient v1", cache: Plug.Crypto.Keys)
  end

  defp relative_url(uri), do: URI.to_string(%URI{path: uri.path || "/", query: uri.query, fragment: uri.fragment})

  defp same_origin?(left, right) do
    {left.scheme, left.host, left.port, left.userinfo} == {right.scheme, right.host, right.port, nil}
  end
end
