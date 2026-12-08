defmodule OperatelyWeb.Api.Goals.TargetInputs do
  @moduledoc """
  Builds changesets for creating and editing goal targets from API inputs.

  Manual targets use the supplied values. KPI-backed targets use a reading the
  caller can view as their baseline and accept an absolute target value or a
  percentage change from that baseline. Edits keep the saved baseline unless
  the caller selects another reading.
  """

  alias Operately.Goals.Target
  alias Operately.Kpis
  alias Operately.Kpis.KpiEntry
  alias Operately.Repo

  def changeset(person, target, inputs) do
    if target.baseline_period || inputs[:kpi_id] || inputs[:baseline_entry_id] || inputs[:percentage_change] do
      measured_changeset(person, target, inputs)
    else
      attrs = %{name: inputs[:name], from: inputs[:start_value], to: inputs[:target_value], unit: inputs[:unit]}
      attrs = if target.id, do: attrs, else: Map.put(attrs, :value, inputs[:start_value])
      {:ok, Target.changeset(target, Map.reject(attrs, fn {_field, value} -> is_nil(value) end))}
    end
  end

  defp measured_changeset(person, target, inputs) do
    kpi_id = inputs[:kpi_id] || target.kpi_id

    with true <- is_nil(target.id) or not is_nil(target.baseline_period),
         true <- not is_nil(kpi_id),
         true <- baseline_fields_match?(target, inputs),
         %{} = kpi <- Repo.get_by_id(Kpis.visible_in_company(person, nil), kpi_id),
         {:ok, baseline} <- baseline(target, kpi, inputs[:baseline_entry_id]),
         {:ok, objective} <- objective(baseline.from, inputs[:percentage_change], inputs[:target_value], target.to),
         true <- objective != baseline.from do
      attrs = Map.merge(baseline, %{name: inputs[:name] || target.name, kpi_id: kpi.id, to: objective})
      attrs = if target.kpi_id == kpi.id, do: attrs, else: Map.put(attrs, :value, baseline.from)
      {:ok, Target.changeset(target, attrs)}
    else
      nil -> {:error, :not_found}
      false -> {:error, :bad_request}
      error -> error
    end
  end

  # The web editor submits the saved baseline and unit even for a name-only edit.
  defp baseline_fields_match?(target, inputs) do
    (is_nil(inputs[:start_value]) or inputs[:start_value] == target.from) and
      (is_nil(inputs[:unit]) or inputs[:unit] == target.unit)
  end

  defp baseline(%{kpi_id: id} = target, %{id: id}, nil), do: {:ok, Map.take(target, [:from, :unit, :baseline_period])}
  defp baseline(_target, _kpi, nil), do: {:error, :bad_request}
  defp baseline(_target, kpi, entry_id) do
    case Repo.get_by(KpiEntry, id: entry_id, kpi_id: kpi.id) do
      nil -> {:error, :not_found}
      entry -> {:ok, %{from: entry.value, unit: kpi.unit, baseline_period: entry.period}}
    end
  end

  defp objective(_from, nil, value, _) when is_number(value), do: {:ok, value}
  defp objective(_from, nil, nil, existing) when is_number(existing), do: {:ok, existing}
  defp objective(from, percent, nil, _) when is_number(percent) and from != 0 do
    {:ok, from + abs(from) * (percent / 100)}
  rescue
    ArithmeticError -> {:error, :bad_request}
  end
  defp objective(_, _, _, _), do: {:error, :bad_request}
end
