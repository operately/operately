defmodule OperatelyWeb.Api.Goals.CheckInInputs do
  alias OperatelyWeb.Api.Helpers

  def decode_target_values(nil, _targets), do: {:ok, nil}

  def decode_target_values(encoded, targets) when is_binary(encoded) do
    with {:ok, values} when is_list(values) <- Jason.decode(encoded),
         {:ok, values} <- decode_values(values),
         :ok <- validate_ids(Enum.map(values, & &1["id"]), targets),
         manual = manual_target_values(values, targets),
         true <- Enum.all?(manual, &is_number(&1["value"])) do
      {:ok, manual}
    else
      _ -> {:error, :bad_request}
    end
  end

  def decode_target_values(_, _), do: {:error, :bad_request}

  def validate_checklist(nil, _checks), do: :ok
  def validate_checklist(items, checks), do: validate_ids(Enum.map(items, & &1.id), checks)

  # Older clients submit every displayed target, including KPI readings.
  defp manual_target_values(values, targets) do
    manual_ids =
      targets
      |> Enum.filter(fn target -> is_nil(Map.get(target, :baseline_period)) end)
      |> MapSet.new(& &1.id)

    Enum.filter(values, fn value -> MapSet.member?(manual_ids, value["id"]) end)
  end

  defp decode_values(values) do
    Enum.reduce_while(values, {:ok, []}, fn
      %{"id" => id} = input, {:ok, acc} when is_binary(id) ->
        with {:ok, id} <- Helpers.decode_id(id),
             {:ok, value} <- Ecto.Type.cast(:float, input["value"]) do
          {:cont, {:ok, [%{"id" => id, "value" => value} | acc]}}
        else
          _ -> {:halt, {:error, :bad_request}}
        end

      _, _ ->
        {:halt, {:error, :bad_request}}
    end)
    |> case do
      {:ok, values} -> {:ok, Enum.reverse(values)}
      error -> error
    end
  end

  defp validate_ids(ids, items) do
    allowed = MapSet.new(items, & &1.id)
    if Enum.uniq(ids) == ids and Enum.all?(ids, &MapSet.member?(allowed, &1)), do: :ok, else: {:error, :bad_request}
  end
end
