defmodule OperatelyWeb.Api.Serializer do
  @valid_levels [:essential, :full]

  alias OperatelyWeb.Api.PageUrls

  def serialize(data) do
    serialize(data, [])
  end

  def serialize(data, opts) do
    opts = Keyword.validate!(opts, level: :essential, company: nil)
    level = opts[:level]
    validate_level(level)

    data
    |> OperatelyWeb.Api.Serializable.serialize(level: level)
    |> maybe_put_typename(data)
    |> PageUrls.attach(data, opts[:company])
  end

  defp maybe_put_typename(result, %mod{}) when is_map(result) do
    case OperatelyWeb.Api.TypeNames.for_module(mod) do
      nil -> result
      name -> Map.put(result, :__typename, name)
    end
  end

  defp maybe_put_typename(result, _original), do: result

  defp validate_level(level) do
    if !Enum.member?(@valid_levels, level) do
      raise ArgumentError, "Invalid level: #{inspect(level)}"
    end
  end
end
