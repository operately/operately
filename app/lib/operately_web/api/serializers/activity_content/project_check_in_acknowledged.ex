defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.ProjectCheckInAcknowledged do
  alias OperatelyWeb.Api.Serializer
  alias OperatelyWeb.Api.Serializers.Activity

  def serialize(content, level: :essential) do
    %{
      project_id: OperatelyWeb.Paths.project_id(content["project"]),
      check_in_id: serialize_check_in_id(content),
      project: Serializer.serialize(content["project"], level: :essential),
      check_in: Activity.serialize_check_in(content["check_in"])
    }
  end

  defp serialize_check_in_id(content) do
    check_in = content["check_in"]

    cond do
      is_map(check_in) and Ecto.assoc_loaded?(check_in) ->
        OperatelyWeb.Paths.project_check_in_id(check_in)

      is_binary(content["check_in_id"]) ->
        Operately.ShortUuid.encode!(content["check_in_id"])

      true ->
        nil
    end
  end
end
