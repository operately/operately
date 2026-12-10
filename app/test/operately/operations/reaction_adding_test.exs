defmodule Operately.Operations.ReactionAddingTest do
  use Operately.DataCase

  alias Operately.Access.Binding
  alias Operately.Notifications
  alias Operately.Notifications.Notification
  alias Operately.Operations.ReactionAdding

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_messages_board(:board, :space)
    |> Factory.add_message(:message, :board)
    |> Factory.add_space_member(:first_reactor, :space)
    |> Factory.add_space_member(:second_reactor, :space)
    |> Factory.add_space_member(:third_reactor, :space)
  end

  test "groups distinct reactors on an unread message notification and starts a new one after it is read", ctx do
    assert {:ok, thumbs_up} = ReactionAdding.run(ctx.first_reactor, ctx.message.id, :message, "👍")
    assert {:ok, celebration} = ReactionAdding.run(ctx.first_reactor, ctx.message.id, :message, "🎉")
    assert {:ok, _} = ReactionAdding.run(ctx.second_reactor, ctx.message.id, :message, "👍")

    assert [{notification, content}] = reaction_notifications(ctx.creator)
    assert content["reactor_ids"] == [ctx.first_reactor.id, ctx.second_reactor.id]
    assert notification.email_batch_id
    assert Notifications.unread_notifications_count(ctx.creator) == 1

    activities = Operately.Activities.list_activities("person", ctx.first_reactor.id, [])
    refute Enum.any?(activities, &(&1.action == "reaction_received"))

    assert {:ok, _} = Notifications.mark_as_read(notification)
    assert {:ok, _} = ReactionAdding.run(ctx.second_reactor, ctx.message.id, :message, "🎉")
    assert {:ok, _} = Operately.Updates.delete_reaction(thumbs_up)
    assert {:ok, _} = Operately.Updates.delete_reaction(celebration)
    assert {:ok, _} = ReactionAdding.run(ctx.first_reactor, ctx.message.id, :message, "👍")
    assert [{_, _}] = reaction_notifications(ctx.creator)

    assert {:ok, _} = ReactionAdding.run(ctx.third_reactor, ctx.message.id, :message, "👍")
    notifications = reaction_notifications(ctx.creator)
    assert length(notifications) == 2
    assert [{unread, content}] = Enum.reject(notifications, fn {row, _} -> row.read end)
    assert unread.id != notification.id
    assert content["reactor_ids"] == [ctx.third_reactor.id]
  end

  test "notifies the comment author and ignores self-reactions", ctx do
    ctx =
      ctx
      |> Factory.preload(:message, :space)
      |> Factory.add_comment(:comment, :message, creator: ctx.first_reactor)

    assert {:ok, _} = ReactionAdding.run(ctx.first_reactor, ctx.comment.id, :comment, "👍")
    assert reaction_notifications(ctx.first_reactor) == []

    assert {:ok, _} = ReactionAdding.run(ctx.second_reactor, ctx.comment.id, :comment, "👍")
    assert [{_, %{"target_id" => target_id, "target_type" => "comment"}}] = reaction_notifications(ctx.first_reactor)
    assert target_id == ctx.comment.id
    assert reaction_notifications(ctx.creator) == []
  end

  test "does not refresh a notification after its recipient loses access to the message", ctx do
    ctx =
      ctx
      |> Factory.add_space(:private, company_permissions: Binding.no_access())
      |> Factory.add_messages_board(:private_board, :private)
      |> Factory.add_space_member(:author, :private)
      |> Factory.add_space_member(:private_first, :private)
      |> Factory.add_space_member(:private_second, :private)

    ctx = Factory.add_message(ctx, :private_message, :private_board, creator: ctx.author)

    assert {:ok, _} = ReactionAdding.run(ctx.private_first, ctx.private_message.id, :message, "👍")
    assert [{_, content}] = reaction_notifications(ctx.author)

    assert {:ok, _} = Operately.Operations.GroupMemberRemoving.run(ctx.creator, ctx.private, ctx.author.id)
    assert {:ok, _} = ReactionAdding.run(ctx.private_second, ctx.private_message.id, :message, "🎉")

    assert [{_, ^content}] = reaction_notifications(ctx.author)
  end

  defp reaction_notifications(person) do
    from(n in Notification,
      join: a in assoc(n, :activity),
      where: n.person_id == ^person.id and a.action == "reaction_received",
      select: {n, a.content}
    )
    |> Repo.all()
  end
end
