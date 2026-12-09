defmodule Operately.Messages.MessagesBoardTest do
  use Operately.DataCase

  alias Operately.Messages.{Message, MessagesBoard}
  alias Operately.Support.QueryCounter

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
  end

  test "loads comment counts in one query as boards are added", ctx do
    ctx =
      ctx
      |> Factory.add_messages_board(:first_board, :space)
      |> Factory.add_messages_board(:second_board, :space)
      |> Factory.add_messages_board(:empty_board, :space)
      |> Factory.add_message(:message_with_two_comments, :first_board, title: "Release notes")
      |> Factory.add_message(:message_without_comments, :first_board, title: "Weekly update")
      |> Factory.add_message(:message_with_one_comment, :second_board)
      |> Factory.preload(:message_with_two_comments, :space)
      |> Factory.preload(:message_with_one_comment, :space)
      |> Factory.add_comment(:first_comment, :message_with_two_comments)
      |> Factory.add_comment(:second_comment, :message_with_two_comments)
      |> Factory.add_comment(:third_comment, :message_with_one_comment)

    messages_query = from(m in Message, order_by: [desc: m.title])
    boards = Repo.preload([ctx.second_board, ctx.empty_board, ctx.first_board], messages: messages_query)
    [_, _, first_board] = boards

    {_, reads} = load_and_count_comment_queries([first_board])
    assert reads == %{"comments" => 1}

    {loaded_boards, reads} = load_and_count_comment_queries(boards)
    assert reads == %{"comments" => 1}
    assert Enum.map(loaded_boards, & &1.id) == Enum.map(boards, & &1.id)

    assert Enum.map(loaded_boards, fn board -> Enum.map(board.messages, & &1.id) end) == [
             [ctx.message_with_one_comment.id],
             [],
             [ctx.message_without_comments.id, ctx.message_with_two_comments.id]
           ]

    messages = Enum.flat_map(loaded_boards, & &1.messages)

    assert Map.new(messages, &{&1.id, &1.comments_count}) == %{
             ctx.message_with_two_comments.id => 2,
             ctx.message_with_one_comment.id => 1,
             ctx.message_without_comments.id => 0
           }
  end

  test "skips the comment query for a batch of empty boards", ctx do
    ctx =
      ctx
      |> Factory.add_messages_board(:first_board, :space)
      |> Factory.add_messages_board(:second_board, :space)

    boards = Repo.preload([ctx.first_board, ctx.second_board], :messages)

    {loaded_boards, reads} = load_and_count_comment_queries(boards)
    assert reads == %{}
    assert loaded_boards == boards
  end

  defp load_and_count_comment_queries(boards) do
    QueryCounter.count_selects(["comments"], fn -> MessagesBoard.load_messages_comments_count(boards) end)
  end
end
