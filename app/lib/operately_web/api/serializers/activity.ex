defmodule OperatelyWeb.Api.Serializers.Activity do
  alias OperatelyWeb.Api.Serializer
  alias OperatelyWeb.Api.TypeNames

  def serialize(activities) when is_list(activities) do
    Enum.map(activities, fn activity ->
      serialize(activity, comment_thread: :minimal)
    end)
  end

  def serialize(activity, comment_thread: comment_thread) do
    TypeNames.tag_module(Operately.Activities.Activity, %{
      id: OperatelyWeb.Paths.activity_id(activity),
      inserted_at: Serializer.serialize(activity.inserted_at),
      action: activity.action,
      author: Serializer.serialize(activity.author, level: :essential),
      comment_thread: activity.comment_thread && serialize_comment_thread(activity.comment_thread, comment_thread),
      content: tag_content(activity.action, Serializer.serialize(content_struct(activity.action, activity.content))),
      notifications: Serializer.serialize(activity.notifications),
      permissions: Serializer.serialize(activity.permissions, level: :full)
    })
  end

  # Space and project activities can reference a goal the viewer cannot open.
  def goal_reference(goal) do
    case Serializer.serialize(goal) do
      nil -> nil
      serialized -> Map.take(serialized, [:__typename, :id, :name, :my_role])
    end
  end

  defp serialize_comment_thread(comment_thread, :minimal) do
    TypeNames.tag_module(Operately.Comments.CommentThread, %{
      id: Operately.ShortUuid.encode!(comment_thread.id),
      message: Jason.encode!(comment_thread.message),
      title: comment_thread.title
    })
  end

  defp serialize_comment_thread(comment_thread, :full) do
    comment_thread
    |> serialize_comment_thread(:minimal)
    |> Map.merge(%{
      reactions: Serializer.serialize(comment_thread.reactions),
      comments:
        Ecto.assoc_loaded?(comment_thread.comments) &&
          Enum.map(comment_thread.comments, fn comment ->
            Map.put(Serializer.serialize(comment), :id, comment.id)
          end),
      subscription_list: Serializer.serialize(comment_thread.subscription_list),
      potential_subscribers: Serializer.serialize(comment_thread.potential_subscribers),
      acknowledged_at: Serializer.serialize(comment_thread.acknowledged_at),
      acknowledged_by: Serializer.serialize(comment_thread.acknowledged_by)
    })
  end

  defp content_struct(_action, %_{} = content), do: content

  defp content_struct(action, content) when is_map(content) do
    case Operately.Activities.content_module(action) do
      nil ->
        content

      module ->
        fields = module.__schema__(:fields) ++ module.__schema__(:associations)
        attributes = Enum.map(fields, fn field -> {field, Map.get(content, Atom.to_string(field), Map.get(content, field))} end)
        struct(module, attributes)
    end
  end

  defp content_struct(_action, content), do: content

  defp tag_content(_action, %{__typename: _} = content), do: content

  defp tag_content(action, content) when is_map(content) do
    TypeNames.tag("activity_content_#{action}", content)
  end

  defp tag_content(_action, content), do: content
end
