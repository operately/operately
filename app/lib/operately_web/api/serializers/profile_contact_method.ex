defimpl OperatelyWeb.Api.Serializable, for: Operately.People.ContactMethod do
  def serialize(method, level: :essential) do
    %{
      id: method.id,
      type: Atom.to_string(method.type),
      label: method.label || "",
      value: method.value,
      preferred: method.preferred
    }
  end

  def serialize(method, level: :full) do
    method
    |> serialize(level: :essential)
    |> Map.merge(%{
      visibility: Atom.to_string(method.visibility),
      viewer_ids: Enum.map(method.viewer_ids, &Operately.ShortUuid.encode!/1)
    })
  end
end
