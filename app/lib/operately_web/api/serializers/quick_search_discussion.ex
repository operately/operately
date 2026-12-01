defimpl OperatelyWeb.Api.Serializable, for: Operately.Search.QuickSearchDiscussion do
  alias OperatelyWeb.Paths

  def serialize(discussion, level: :essential) do
    %{
      id: Paths.message_id(discussion),
      title: discussion.title,
      context: discussion.context,
      project_id: discussion.project_id && Paths.project_id(discussion.project_id),
      goal_id: discussion.goal_id && Paths.goal_id(discussion.goal_id)
    }
  end
end
