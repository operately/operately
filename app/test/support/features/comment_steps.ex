defmodule Operately.Support.Features.CommentSteps do
  import ExUnit.Assertions

  alias Operately.Repo
  alias Operately.Support.Features.UI
  alias Operately.Updates.Comment
  alias OperatelyWeb.Paths

  def post_first(ctx, entity_type, entity_id, text) do
    ctx
    |> UI.click(testid: "add-comment")
    |> UI.fill_rich_text(text)
    |> UI.click(testid: "post-comment")
    |> UI.refute_has(testid: "post-comment")

    assert {:ok, comment} = Wallaby.Browser.retry(fn -> Comment.get(:system, entity_id: entity_id, entity_type: entity_type) end)

    ctx
    |> UI.assert_has(testid: "comment-#{Paths.comment_id(comment)}")
    |> Map.put(:comment, comment)
  end

  def assert_deleted(ctx) do
    # The UI hides the comment before the delete request finishes.
    UI.refute_has(ctx, testid: "comment-#{Paths.comment_id(ctx.comment)}")

    assert {:ok, :deleted} =
             Wallaby.Browser.retry(fn ->
               if Repo.get(Comment, ctx.comment.id), do: {:error, :still_present}, else: {:ok, :deleted}
             end)

    ctx
  end
end
