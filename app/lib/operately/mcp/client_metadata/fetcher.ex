defmodule Operately.Mcp.ClientMetadata.Fetcher do
  alias Operately.Mcp.ClientMetadata.{Cache, SafeUrl}
  alias Operately.Mcp.{Observability, RateLimit}

  @doc """
  Fetches and caches a decoded CIMD metadata document.
  """
  def fetch(client_id) when is_binary(client_id) do
    case Cache.get(client_id) do
      {:ok, document} ->
        Observability.cimd_fetch(%{client_id: client_id, result: "ok", cache: "hit"})
        {:ok, document}

      :miss ->
        with :ok <- check_rate_limit(client_id),
             :ok <- SafeUrl.validate(client_id),
             {:ok, body, headers} <- http_get(client_id),
             {:ok, document} <- decode_json(body),
             :ok <- Cache.put(client_id, document, cache_ttl(headers)) do
          Observability.cimd_fetch(%{client_id: client_id, result: "ok", cache: "miss"})
          {:ok, document}
        else
          {:error, reason} = error ->
            Observability.cimd_fetch(%{
              client_id: client_id,
              result: Observability.cimd_result(reason),
              cache: "miss"
            })

            error
        end
    end
  end

  def fetch(_), do: {:error, :fetch_failed}

  defp check_rate_limit(client_id) do
    case RateLimit.check(:cimd_fetch_url, client_id: client_id) do
      :ok ->
        :ok

      {:error, retry_after} ->
        Observability.rate_limited(%{
          action: "cimd_fetch_url",
          retry_after: retry_after,
          client_id: client_id
        })

        {:error, :rate_limited}
    end
  end

  defp http_get(url) do
    max_bytes = max_response_bytes()

    case Req.get(url,
           redirect: false,
           headers: [{"accept-encoding", "identity"}],
           compressed: false,
           decode_body: false,
           receive_timeout: fetch_timeout_ms(),
           into: &receive_chunk(&1, &2, max_bytes)
         ) do
      {:ok, response} -> complete_response(response)
      {:error, _reason} -> {:error, :fetch_failed}
    end
  end

  defp receive_chunk({:data, chunk}, {request, response}, max_bytes) do
    {bytes_received, chunks} = response_buffer(response)
    total_bytes = bytes_received + byte_size(chunk)

    if total_bytes <= max_bytes and valid_response?(response) do
      {:cont, {request, %{response | body: {total_bytes, [chunk | chunks]}}}}
    else
      # Req can return a successful HTTP result when the callback halts.
      {:halt, {request, %{response | body: :rejected}}}
    end
  end

  defp complete_response(response) do
    if response.body != :rejected and valid_response?(response) do
      {_, chunks} = response_buffer(response)
      body = chunks |> Enum.reverse() |> IO.iodata_to_binary()
      {:ok, body, response.headers}
    else
      {:error, :invalid_response}
    end
  end

  defp response_buffer(%{body: ""}), do: {0, []}
  defp response_buffer(%{body: {_, _} = buffer}), do: buffer

  defp valid_response?(%{status: 200} = response) do
    case Req.Response.get_header(response, "content-encoding") do
      [] -> true
      [encoding] -> String.downcase(encoding, :ascii) == "identity"
      _ -> false
    end
  end

  defp valid_response?(_response), do: false

  defp decode_json(body) do
    case Jason.decode(body) do
      {:ok, document} when is_map(document) -> {:ok, document}
      _ -> {:error, :invalid_response}
    end
  end

  defp cache_ttl(headers) do
    headers
    |> normalize_headers()
    |> Map.get("cache-control")
    |> parse_max_age()
    |> case do
      nil -> default_cache_ttl_seconds()
      max_age -> min(max_age, max_age_cap_seconds())
    end
  end

  defp parse_max_age(nil), do: nil

  defp parse_max_age(cache_control) when is_binary(cache_control) do
    cache_control
    |> String.split(",")
    |> Enum.find_value(fn part ->
      part = String.trim(part)

      case String.split(part, "=", parts: 2) do
        ["max-age", value] ->
          case Integer.parse(String.trim(value)) do
            {max_age, ""} when max_age >= 0 -> max_age
            _ -> nil
          end

        _ ->
          nil
      end
    end)
  end

  defp normalize_headers(headers) when is_map(headers) do
    Map.new(headers, fn {key, value} ->
      key =
        case key do
          key when is_atom(key) -> key |> Atom.to_string() |> String.downcase()
          key when is_binary(key) -> String.downcase(key)
          key -> key
        end

      {key, List.first(List.wrap(value))}
    end)
  end

  defp fetch_timeout_ms, do: Application.get_env(:operately, :mcp_cimd_fetch_timeout_ms, 5_000)
  defp max_response_bytes, do: Application.get_env(:operately, :mcp_cimd_max_response_bytes, 32_768)
  defp default_cache_ttl_seconds, do: Application.get_env(:operately, :mcp_cimd_cache_ttl_seconds, 86_400)
  defp max_age_cap_seconds, do: Application.get_env(:operately, :mcp_cimd_cache_max_age_cap_seconds, 604_800)
end
