defprotocol OperatelyWeb.Api.Serializable do
  @doc """
  Defines the serialization protocol for the Operately API, which
  converts models to JSON-serializable data structures.

  Implementation for a given model should define a `serialize/2`
  function that takes the model and an options map, and returns
  a JSON-serializable data structure.

  The implementations should be placed in the `OperatelyWeb.Api.Serializers`
  """

  @fallback_to_any true
  def serialize(data, opts)
end
