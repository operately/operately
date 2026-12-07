defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.CompanyAdminAdded do
  alias OperatelyWeb.Api.Serializer

  def serialize(content, level: :essential) do
    %{
      company: Serializer.serialize(content["company"], level: :essential),
      people: content["people"]
    }
  end
end
