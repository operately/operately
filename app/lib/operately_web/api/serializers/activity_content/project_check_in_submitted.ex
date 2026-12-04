defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.ProjectCheckInSubmitted do
  alias OperatelyWeb.Api.Serializer
  alias OperatelyWeb.Api.Serializers.Activity

  def serialize(content, level: :essential) do
    %{
      project: Serializer.serialize(content["project"], level: :essential),
      check_in: Activity.serialize_check_in(content["check_in"])
    }
  end
end
