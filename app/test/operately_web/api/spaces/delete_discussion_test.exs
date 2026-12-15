defmodule OperatelyWeb.Api.Spaces.DeleteDiscussionTest do
  use OperatelyWeb.TurboCase

  alias Operately.Messages.Message
  alias Operately.Repo

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:marketing_space)
    |> Factory.add_messages_board(:messages, :marketing_space)
    |> Factory.add_message(:message, :messages)
    |> Factory.add_draft_message(:draft, :messages)
  end

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = request(ctx.conn, ctx.message)
    end
  end

  describe "functionality" do
    setup ctx do
      Factory.log_in_person(ctx, :creator)
    end

    test "it deletes the message, its replies, reactions, subscriptions and search entry", ctx do
      ctx =
        ctx
        |> Factory.preload(:message, :space)
        |> Factory.add_comment(:reply, :message)
        |> Factory.add_reactions(:reaction, :message)
        |> Factory.add_reactions(:reply_reaction, :reply)

      list = Repo.get!(Operately.Notifications.SubscriptionList, ctx.message.subscription_list_id)
      assert {:ok, _} = Operately.Search.SourceIndexer.sync("discussion", ctx.message.id)
      entry = Repo.get_by!(Operately.Search.Entry, source_type: :discussion, source_id: ctx.message.id)

      assert {200, _} = request(ctx.conn, ctx.message)
      for record <- [ctx.message, ctx.reply, ctx.reaction, ctx.reply_reaction, list, entry], do: refute(Repo.reload(record))

      # A request can have loaded its target before the deletion committed.
      assert {:error, :not_found} = Operately.Operations.CommentAdding.run(ctx.creator, ctx.message, :message, ctx.reply.content)
      assert {:error, :not_found} = Operately.Operations.ReactionAdding.run(ctx.creator, ctx.message.id, :message, "👍")
      assert {:error, :not_found} = Operately.Operations.ReactionAdding.run(ctx.creator, ctx.reply.id, :comment, "👍")
      assert {:error, :not_found} = Operately.Operations.CommentEditing.run(ctx.creator, ctx.reply, ctx.reply.content)
      assert {:ok, _} = Operately.Operations.CommentDeleting.run(ctx.creator, ctx.reply, :message)
    end

    test "it deletes a draft message", ctx do
      assert {200, _} = request(ctx.conn, ctx.draft)
      refute Repo.get(Message, ctx.draft.id)
      assert {404, _} = request(ctx.conn, ctx.draft)
    end
  end

  defp request(conn, message) do
    mutation(conn, [:spaces, :delete_discussion], %{id: Paths.message_id(message)})
  end
end
