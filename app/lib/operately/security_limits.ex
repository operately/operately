defmodule Operately.SecurityLimits do
  @moduledoc "Site-wide thresholds for the per-instance abuse counters."

  use Ecto.Schema
  import Ecto.Changeset
  import Ecto.Query

  alias Operately.Repo
  alias Operately.SecurityLimits.Cache

  @defaults %{requests_per_ip: 1_200, requests_per_account: 300, distinct_failures: 50, admin_denials: 3, internal_network_blocks: 2}
  @ranges %{requests_per_ip: 120..100_000, requests_per_account: 60..10_000, distinct_failures: 5..500, admin_denials: 2..100, internal_network_blocks: 2..100}
  @fields Map.keys(@defaults)

  schema "security_limits" do
    field :version, :integer
    field :requests_per_ip, :integer
    field :requests_per_account, :integer
    field :distinct_failures, :integer
    field :admin_denials, :integer
    field :internal_network_blocks, :integer
  end

  def defaults, do: @defaults
  def ranges, do: @ranges

  def get!, do: Repo.get!(__MODULE__, 1)

  def ip_requests, do: %{limit: Cache.get().requests_per_ip, period_seconds: 60, keys: [:ip]}
  def account_requests, do: %{limit: Cache.get().requests_per_account, period_seconds: 60}
  def distinct_failures, do: %{limit: Cache.get().distinct_failures, period_seconds: 60}
  def admin_denials, do: %{limit: Cache.get().admin_denials, period_seconds: 300}
  def internal_network_blocks, do: %{limit: Cache.get().internal_network_blocks, period_seconds: 300}

  @doc "Replaces all thresholds in one conditional write. Call outside a transaction so only committed changes are published."
  def update(expected_version, attrs) do
    if Repo.in_transaction?() do
      {:error, :in_transaction}
    else
      with {:ok, limits} <- apply_action(changeset(attrs), :update),
           {:ok, saved} <- save(expected_version, limits) do
        Cache.changed(saved)
        {:ok, saved}
      end
    end
  end

  defp changeset(attrs) do
    changeset = %__MODULE__{} |> cast(attrs, @fields) |> validate_required(@fields)

    Enum.reduce(@ranges, changeset, fn {field, range}, acc ->
      validate_number(acc, field, greater_than_or_equal_to: range.first, less_than_or_equal_to: range.last)
    end)
  end

  defp save(expected_version, limits) do
    query = from s in __MODULE__, where: s.id == 1 and s.version == ^expected_version, select: s
    values = Map.take(limits, @fields) |> Map.to_list()

    case Repo.update_all(query, set: values, inc: [version: 1]) do
      {1, [saved]} -> {:ok, saved}
      {0, []} -> {:error, :changed}
    end
  end
end
