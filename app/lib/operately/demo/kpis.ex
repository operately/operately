defmodule Operately.Demo.Kpis do
  alias Operately.Assignments.KpiSchedule
  alias Operately.Demo.{Resources, RichText}
  alias Operately.Kpis
  alias Operately.Kpis.KpiEntry
  alias Operately.Repo

  def create_kpis(resources, space, kpis) do
    today = Date.utc_today()

    Enum.each(kpis, fn definition ->
      champion = Resources.get(resources, definition.champion)

      {:ok, kpi} =
        Kpis.create_kpi(champion, %{
          space_id: space.id,
          champion_id: champion.id,
          name: definition.name,
          unit: definition.unit,
          cadence: definition.cadence,
          description: RichText.from_string(definition.description)
        })

      seed_history(kpi, definition.values, today)
    end)
  end

  defp seed_history(kpi, values, today) do
    {current_period_start, _} = KpiSchedule.current_period(kpi.cadence, today)

    # Import completed periods without creating a new feed item for each historical value.
    values
    |> Enum.with_index(-length(values))
    |> Enum.each(fn {value, offset} ->
      KpiEntry.changeset(%{
        kpi_id: kpi.id,
        recorded_by_id: kpi.champion_id,
        value: value,
        period: shift_period(current_period_start, kpi.cadence, offset)
      })
      |> Repo.insert!()
    end)
  end

  defp shift_period(start, :weekly, offset), do: Date.shift(start, week: offset)
  defp shift_period(start, :monthly, offset), do: Date.shift(start, month: offset)
end
