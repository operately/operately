defmodule Operately.People.VerificationCode do
  @moduledoc """
  Shared rules for email changes and invitation verification.
  Callers lock the request and commit incorrect attempts even when verification fails.
  """

  alias Operately.Repo

  @max_sends_per_hour 10

  def generate do
    # Rejection sampling keeps the alphanumeric characters uniformly distributed.
    Stream.repeatedly(fn -> :crypto.strong_rand_bytes(1) |> :binary.first() end)
    |> Stream.filter(&(&1 < 252))
    |> Stream.take(6)
    |> Enum.map_join(&String.at("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789", rem(&1, 36)))
  end

  def retry_after(sends, now, opts) do
    cooldown =
      case sends do
        [] -> 0
        [latest | _] -> 60 - DateTime.diff(now, latest)
      end

    hourly = if length(sends) >= @max_sends_per_hour, do: 3600 - DateTime.diff(now, Enum.at(sends, @max_sends_per_hour - 1)), else: 0
    if Keyword.get(opts, :skip_cooldown, false), do: max(0, hourly), else: Enum.max([0, cooldown, hourly])
  end

  def check_validity(request) do
    cond do
      request.attempts >= 5 -> {:error, :too_many_attempts}
      DateTime.compare(request.expires_at, DateTime.utc_now()) != :gt -> {:error, :code_expired}
      true -> :ok
    end
  end

  def verify_code(request, code) do
    normalized = if is_binary(code), do: code |> String.trim() |> String.upcase() |> String.replace(~r/[\s-]/u, ""), else: ""
    valid = Regex.match?(~r/^[A-Z0-9]{6}$/, normalized) and Plug.Crypto.secure_compare(request.code_hash, :crypto.hash(:sha256, normalized))

    if valid do
      :ok
    else
      attempts = request.attempts + 1
      request |> Ecto.Changeset.change(attempts: attempts) |> Repo.update!()
      # Return the error normally so this attempt is committed, not rolled back.
      {:error, if(attempts >= 5, do: :too_many_attempts, else: :invalid_code)}
    end
  end
end
