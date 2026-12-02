defmodule Operately.Blobs.S3Http do
  require Logger

  alias Operately.Blobs.S3Config

  @download_recv_timeout_ms 60_000
  @metadata_timeout_ms 10_000
  @upload_chunk_size_bytes 64 * 1024
  @upload_connect_timeout_ms 30_000
  @upload_recv_timeout_ms 3_600_000
  @upload_request_opts [
    connect_options: [timeout: @upload_connect_timeout_ms],
    pool_timeout: @upload_connect_timeout_ms,
    receive_timeout: @upload_recv_timeout_ms,
    retry: false,
    redirect: false
  ]

  def object_size(path) when is_binary(path) do
    with {:ok, url} <- S3Config.presigned_url(:head, path, [], [], expires_in: 3600) do
      case Req.head(url,
             connect_options: [timeout: @metadata_timeout_ms],
             pool_timeout: @metadata_timeout_ms,
             receive_timeout: @metadata_timeout_ms,
             retry: false,
             redirect: false
           ) do
        {:ok, %Req.Response{status: 200, headers: headers}} -> content_length(headers)
        {:ok, %Req.Response{status: 404}} -> {:error, :not_found}
        {:ok, %Req.Response{status: status}} -> {:error, {:http_error, status}}
        {:error, reason} -> {:error, reason}
      end
    end
  end

  defp content_length(headers) when is_map(headers) do
    case Map.get(headers, "content-length") do
      [value] when is_binary(value) ->
        case Integer.parse(value) do
          {size, ""} when size >= 0 -> {:ok, size}
          _ -> {:error, :invalid_metadata}
        end

      _ ->
        {:error, :invalid_metadata}
    end
  end

  defp content_length(_headers), do: {:error, :invalid_metadata}

  def put_file(path, source_path, headers) when is_binary(path) and is_binary(source_path) and is_list(headers) do
    with {:ok, url} <- S3Config.presigned_url(:put, path, headers, [], expires_in: 3600) do
      put_with_retry(url, source_path, headers)
    end
  end

  defp put_with_retry(url, source_path, headers) do
    case request_put(url, source_path, headers) do
      :ok ->
        :ok

      {:error, reason} = error ->
        if retryable_put_error?(reason) do
          Logger.warning("Retrying S3 file upload after transient failure: #{retry_log_reason(reason)}")
          request_put(url, source_path, headers)
        else
          error
        end
    end
  end

  defp request_put(url, source_path, headers) do
    request_opts =
      @upload_request_opts
      |> Keyword.put(:headers, headers)
      |> Keyword.put(:body, File.stream!(source_path, @upload_chunk_size_bytes))

    try do
      case Req.put(url, request_opts) do
        {:ok, %Req.Response{status: status}} when status in 200..299 ->
          :ok

        {:ok, %Req.Response{status: status, body: body}} ->
          {:error, {:http_error, status, body}}

        {:error, %Req.TransportError{reason: reason}} ->
          {:error, reason}

        {:error, reason} ->
          {:error, reason}
      end
    catch
      :exit, reason ->
        if transient_request_exit?(reason) do
          {:error, {:request_exit, root_exit_reason(reason)}}
        else
          exit(reason)
        end
    end
  end

  defp retryable_put_error?({:request_exit, _reason}), do: true
  defp retryable_put_error?({:http_error, status, _body}) when status in [408, 429], do: true
  defp retryable_put_error?({:http_error, status, _body}) when status in 500..599, do: true
  defp retryable_put_error?(reason) when reason in [:timeout, :connect_timeout, :closed, :econnreset], do: true
  defp retryable_put_error?(_reason), do: false

  defp transient_request_exit?(reason) do
    case root_exit_reason(reason) do
      reason when reason in [:noproc, :normal, :shutdown, :timeout] -> true
      {reason, _detail} when reason in [:noproc, :shutdown] -> true
      _reason -> false
    end
  end

  defp root_exit_reason({reason, {module, :call, _args}}) when module in [:gen_statem, GenServer], do: reason
  defp root_exit_reason(reason), do: reason

  defp retry_log_reason({:request_exit, _reason}), do: "request_exit"
  defp retry_log_reason({:http_error, status, _body}), do: "http_status=#{status}"
  defp retry_log_reason(reason), do: inspect(reason)

  def download_to_file(path, dest_path) when is_binary(path) and is_binary(dest_path) do
    File.mkdir_p!(Path.dirname(dest_path))

    with {:ok, url} <- S3Config.presigned_url(:get, path, [], [], expires_in: 3600) do
      case File.open(dest_path, [:write, :binary]) do
        {:ok, file} ->
          result = stream_download(url, file)
          File.close(file)

          case result do
            :ok ->
              :ok

            {:error, _reason} = error ->
              _ = File.rm(dest_path)
              error
          end

        {:error, reason} ->
          {:error, reason}
      end
    end
  end

  def delete_object(path) when is_binary(path) do
    with {:ok, url} <- S3Config.presigned_url(:delete, path, [], [], expires_in: 3600),
         {:ok, status, _resp_headers, body} <- :hackney.request(:delete, url, [], "", []) do
      case status do
        status when status in 200..299 -> :ok
        status -> {:error, {:http_error, status, body}}
      end
    end
  end

  defp stream_download(url, file) do
    opts = [:async, {:recv_timeout, @download_recv_timeout_ms}]

    case :hackney.request(:get, url, [], "", opts) do
      {:ok, ref} ->
        await_status(ref, file)

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp await_status(ref, file) do
    receive do
      {:hackney_response, ^ref, {:status, status, _reason}} when status in 200..299 ->
        await_headers(ref, file)

      {:hackney_response, ^ref, {:status, status, _reason}} ->
        read_error_body(ref, status)

      {:hackney_response, ^ref, {:error, reason}} ->
        {:error, reason}
    after
      @download_recv_timeout_ms ->
        close_request(ref)
        {:error, :timeout}
    end
  end

  defp await_headers(ref, file) do
    receive do
      {:hackney_response, ^ref, {:headers, _headers}} ->
        stream_body(ref, file)

      {:hackney_response, ^ref, chunk} when is_binary(chunk) ->
        write_chunk(ref, file, chunk)

      {:hackney_response, ^ref, :done} ->
        :ok

      {:hackney_response, ^ref, {:error, reason}} ->
        {:error, reason}
    after
      @download_recv_timeout_ms ->
        close_request(ref)
        {:error, :timeout}
    end
  end

  defp stream_body(ref, file) do
    receive do
      {:hackney_response, ^ref, chunk} when is_binary(chunk) ->
        write_chunk(ref, file, chunk)

      {:hackney_response, ^ref, :done} ->
        :ok

      {:hackney_response, ^ref, {:error, reason}} ->
        {:error, reason}
    after
      @download_recv_timeout_ms ->
        close_request(ref)
        {:error, :timeout}
    end
  end

  defp write_chunk(ref, file, chunk) do
    :ok = IO.binwrite(file, chunk)
    stream_body(ref, file)
  end

  defp read_error_body(ref, status) do
    case collect_error_body(ref, []) do
      {:ok, body} -> {:error, {:http_error, status, body}}
      {:error, reason} -> {:error, {:http_error, status, inspect(reason)}}
    end
  end

  defp collect_error_body(ref, chunks) do
    receive do
      {:hackney_response, ^ref, {:headers, _headers}} ->
        collect_error_body(ref, chunks)

      {:hackney_response, ^ref, chunk} when is_binary(chunk) ->
        collect_error_body(ref, [chunk | chunks])

      {:hackney_response, ^ref, :done} ->
        {:ok, chunks |> Enum.reverse() |> IO.iodata_to_binary()}

      {:hackney_response, ^ref, {:error, reason}} ->
        {:error, reason}
    after
      @download_recv_timeout_ms ->
        close_request(ref)
        {:error, :timeout}
    end
  end

  defp close_request(ref) do
    try do
      :hackney.close(ref)
    catch
      _, _ -> :ok
    end
  end
end
