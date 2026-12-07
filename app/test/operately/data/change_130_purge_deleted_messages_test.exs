defmodule Operately.Data.Change130PurgeDeletedMessagesTest do
  use Operately.DataCase

  alias Operately.Notifications.SubscriptionList
  alias Operately.Search.{Entry, SourceIndexer}

  test "purges marked messages and their children while preserving live discussions", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_messages_board(:board, :space)
      |> Factory.add_message(:deleted, :board)
      |> Factory.add_message(:live, :board)
      |> Factory.preload(:deleted, :space)
      |> Factory.preload(:live, :space)
      |> Factory.add_comment(:reply, :deleted)
      |> Factory.add_comment(:live_reply, :live)
      |> Factory.add_reactions(:reaction, :deleted)
      |> Factory.add_reactions(:reply_reaction, :reply)

    assert {:ok, _} = SourceIndexer.sync("discussion", ctx.deleted.id)
    search_entry = Repo.get_by!(Entry, source_type: :discussion, source_id: ctx.deleted.id)
    list = Repo.get!(SubscriptionList, ctx.deleted.subscription_list_id)

    migrate(:down)

    from(m in "messages", where: type(m.id, :binary_id) == ^ctx.deleted.id)
    |> Repo.update_all(set: [deleted_at: DateTime.utc_now()])

    migrate(:up)

    for record <- [ctx.deleted, ctx.reply, ctx.reaction, ctx.reply_reaction, list, search_entry], do: refute(Repo.reload(record))
    for record <- [ctx.live, ctx.live_reply], do: assert(Repo.reload(record))
    assert Repo.get(SubscriptionList, ctx.live.subscription_list_id)
  end

  defp migrate(direction) do
    module = Operately.Repo.Migrations.RemoveSoftDeletionFromMessages
    unless Code.ensure_loaded?(module), do: Code.require_file("priv/repo/migrations/20261204155611_remove_soft_deletion_from_messages.exs")
    Ecto.Migration.Runner.run(Repo, Repo.config(), 20_261_204_155_611, module, :forward, direction, direction, log: false)
  end
end
