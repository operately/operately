defmodule OperatelyWeb.Api.Helpers.Inputs do
  def validate_optional_company_member(_company_id, nil), do: {:ok, :valid}

  def validate_optional_company_member(company_id, person_id) do
    case Operately.People.validate_active_company_members(company_id, [person_id]) do
      :ok -> {:ok, :valid}
      error -> error
    end
  end

  def optional_list(inputs, body_params, key) do
    # TurboConnect decodes explicit null as [], so check the raw request to treat null as omitted.
    case Map.get(body_params, Atom.to_string(key), :omitted) do
      nil -> nil
      _ -> inputs[key]
    end
  end

  def parse_includes(inputs, includes) do
    always_include = Keyword.get_values(includes, :always_include)

    Enum.reduce(inputs, [], fn {key, value}, acc ->
      rule = Keyword.get(includes, key)

      if rule && value do
        [rule | acc]
      else
        acc
      end
    end)
    |> Enum.concat(always_include)
  end
end
