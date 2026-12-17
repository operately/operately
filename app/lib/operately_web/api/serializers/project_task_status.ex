defimpl OperatelyWeb.Api.Serializable, for: Operately.Tasks.Status do
  def serialize(task_status, level: :essential) do
    %{
      id: task_status.id,
      label: task_status.label,
      color: Atom.to_string(task_status.color),
      index: task_status.index,
      value: task_status.value,
      closed: task_status.closed
    }
    |> put_display_color(task_status.display_color)
  end

  defp put_display_color(status, nil), do: status
  defp put_display_color(status, color), do: Map.put(status, :display_color, Atom.to_string(color))
end
