defimpl OperatelyWeb.Api.Serializable, for: Operately.Search.QuickSearchDiscussion do
  alias OperatelyWeb.Paths

  def serialize(discussion, level: :essential) do
    %{
      id: Paths.message_id(discussion),
      title: discussion.title,
      context: discussion.context,
      project_id: project_id(discussion.project_id)
    }
  end

  defp project_id(nil), do: nil
  defp project_id(id), do: Paths.project_id(id)
end
