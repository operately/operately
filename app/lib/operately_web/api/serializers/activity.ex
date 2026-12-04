defmodule OperatelyWeb.Api.Serializers.Activity do
  alias OperatelyWeb.Paths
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
      inserted_at: OperatelyWeb.Api.Serializer.serialize(activity.inserted_at),
      action: activity.action,
      author: OperatelyWeb.Api.Serializer.serialize(activity.author, level: :essential),
      comment_thread: activity.comment_thread && serialize_comment_thread(activity.comment_thread, comment_thread),
      content: tag_content(activity.action, Serializer.serialize(content_struct(activity.action, activity.content))),
      notifications: OperatelyWeb.Api.Serializer.serialize(activity.notifications),
      permissions: OperatelyWeb.Api.Serializer.serialize(activity.permissions, level: :full)
    })
  end

  def serialize_comment_thread(comment_thread, :minimal) do
    TypeNames.tag_module(Operately.Comments.CommentThread, %{
      id: Operately.ShortUuid.encode!(comment_thread.id),
      message: Jason.encode!(comment_thread.message),
      title: comment_thread.title
    })
  end

  def serialize_comment_thread(comment_thread, :full) do
    TypeNames.tag_module(Operately.Comments.CommentThread, %{
      id: Operately.ShortUuid.encode!(comment_thread.id),
      message: Jason.encode!(comment_thread.message),
      title: comment_thread.title,
      reactions: OperatelyWeb.Api.Serializer.serialize(comment_thread.reactions),
      comments:
        Ecto.assoc_loaded?(comment_thread.comments) &&
          Enum.map(comment_thread.comments, fn c ->
            TypeNames.tag_module(Operately.Updates.Comment, %{
              id: c.id,
              content: Jason.encode!(c.content),
              inserted_at: OperatelyWeb.Api.Serializer.serialize(c.inserted_at),
              author: OperatelyWeb.Api.Serializer.serialize(c.author, level: :essential),
              reactions: OperatelyWeb.Api.Serializer.serialize(c.reactions)
            })
          end),
      subscription_list: OperatelyWeb.Api.Serializer.serialize(comment_thread.subscription_list),
      potential_subscribers: OperatelyWeb.Api.Serializer.serialize(comment_thread.potential_subscribers),
      acknowledged_at: OperatelyWeb.Api.Serializer.serialize(comment_thread.acknowledged_at),
      acknowledged_by: OperatelyWeb.Api.Serializer.serialize(comment_thread.acknowledged_by)
    })
  end

  #
  # Utility serializers
  #

  def serialize_goal(nil), do: nil

  def serialize_goal(goal) do
    TypeNames.tag_module(Operately.Goals.Goal, %{
      id: Paths.goal_id(goal),
      name: goal.name,
      my_role: goal.my_role
    })
  end

  def serialize_space(space) do
    TypeNames.tag_module(Operately.Groups.Group, %{
      id: OperatelyWeb.Paths.space_id(space),
      name: space.name
    })
  end

  def serialize_discussion(nil), do: nil
  def serialize_discussion(%Ecto.Association.NotLoaded{}), do: nil

  def serialize_discussion(message) do
    TypeNames.tag_module(Operately.Messages.Message, %{
      id: OperatelyWeb.Paths.message_id(message),
      title: message.title,
      body: message.body
    })
  end

  def serialize_check_in(nil), do: nil

  def serialize_check_in(check_in) do
    if Ecto.assoc_loaded?(check_in) do
      TypeNames.tag_module(Operately.Projects.CheckIn, %{
        id: OperatelyWeb.Paths.project_check_in_id(check_in),
        inserted_at: OperatelyWeb.Api.Serializer.serialize(check_in.inserted_at),
        status: check_in.status,
        description: check_in.description
      })
    end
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
