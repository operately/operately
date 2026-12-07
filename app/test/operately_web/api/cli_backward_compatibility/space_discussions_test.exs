defmodule OperatelyWeb.Api.CliBackwardCompatibility.SpaceDiscussionsTest do
  use OperatelyWeb.TurboCase, async: true

  test "the retired archive command preserves the discussion until the replacement command is used", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_messages_board(:board, :space)
      |> Factory.add_message(:discussion, :board)
      |> Factory.add_api_token(:token, :creator, read_only: false)

    inputs = %{id: Paths.message_id(ctx.discussion)}

    assert {410, %{error: "Gone", message: message}} = external_mutation(ctx.conn, ctx.token, "spaces/archive_discussion", inputs)
    assert message =~ "Update the Operately CLI"
    assert message =~ "op spaces delete_discussion"
    assert Operately.Repo.reload(ctx.discussion)

    assert {200, _} = external_mutation(ctx.conn, ctx.token, "spaces/delete_discussion", inputs)
    refute Operately.Repo.reload(ctx.discussion)
  end
end
