defmodule Operately.Data.Change113CreateSubscriptionListsForKpis do
  import Ecto.Query, only: [from: 2]

  alias Operately.Repo
  alias __MODULE__.{Kpi, Subscription, SubscriptionList}

  def run do
    Repo.transaction(fn ->
      rows = load_subscription_links()
      validate_list_ownership!(rows)
      Enum.each(rows, &ensure_subscription_list/1)
    end)
  end

  defp load_subscription_links do
    from(kpi in Kpi,
      left_join: list in SubscriptionList,
      on: list.parent_id == kpi.id and list.parent_type == :kpi,
      left_join: subscription in Subscription,
      on: subscription.subscription_list_id == list.id and subscription.person_id == kpi.champion_id,
      select: {kpi, list.id, subscription.id}
    )
    |> Repo.all()
  end

  defp validate_list_ownership!(rows) do
    # The unique subscription index allows at most one row per list and champion.
    rows
    |> Enum.frequencies_by(fn {kpi, _, _} -> kpi.id end)
    |> Enum.each(fn {kpi_id, count} ->
      if count > 1, do: raise("Multiple subscription lists for KPI #{kpi_id}")
    end)
  end

  defp ensure_subscription_list({kpi, list_id, subscription_id}) do
    list_id = list_id || create_subscription_list(kpi.id)
    update_kpi(kpi, list_id)
    subscribe_champion(kpi.champion_id, list_id, subscription_id)
  end

  defp create_subscription_list(kpi_id) do
    {:ok, list} = SubscriptionList.create(%{parent_id: kpi_id, parent_type: :kpi})
    list.id
  end

  defp update_kpi(kpi, list_id) do
    if kpi.subscription_list_id != list_id do
      {:ok, _} = Kpi.update(kpi, %{subscription_list_id: list_id})
    end
  end

  defp subscribe_champion(champion_id, list_id, nil) when not is_nil(champion_id) do
    {:ok, _} =
      Subscription.create(%{
        subscription_list_id: list_id,
        person_id: champion_id,
        type: :invited
      })

    :ok
  end

  defp subscribe_champion(_champion_id, _list_id, _subscription_id), do: :ok

  defmodule Kpi do
    use Operately.Schema

    schema "kpis" do
      field :subscription_list_id, :binary_id
      field :champion_id, Ecto.UUID

      timestamps()
    end

    def changeset(kpi, attrs) do
      kpi
      |> cast(attrs, [:subscription_list_id])
    end

    def update(kpi, attrs), do: changeset(kpi, attrs) |> Repo.update()
  end

  defmodule SubscriptionList do
    use Operately.Schema

    schema "subscription_lists" do
      field :parent_id, Ecto.UUID
      field :parent_type, Ecto.Enum, values: [:kpi]
      field :send_to_everyone, :boolean, default: false

      timestamps()
    end

    def changeset(attrs) do
      %__MODULE__{}
      |> cast(attrs, [:parent_id, :parent_type, :send_to_everyone])
    end

    def create(attrs), do: changeset(attrs) |> Repo.insert()
  end

  defmodule Subscription do
    use Operately.Schema

    schema "subscriptions" do
      field :subscription_list_id, Ecto.UUID
      field :person_id, Ecto.UUID
      field :type, Ecto.Enum, values: [:invited, :joined, :mentioned]
      field :canceled, :boolean, default: false

      timestamps()
    end

    def changeset(attrs) do
      %__MODULE__{}
      |> cast(attrs, [:subscription_list_id, :person_id, :type, :canceled])
    end

    def create(attrs), do: changeset(attrs) |> Repo.insert()
  end
end
