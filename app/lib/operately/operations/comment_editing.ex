defmodule Operately.Operations.CommentEditing do
  alias Ecto.Multi
  alias Operately.Updates.Comment
  alias Operately.Operations.CommentEditing.Subscriptions
  alias Operately.Operations.Discussions.SharedSteps
  alias Operately.Repo

  def run(comment, new_content) do
    changeset = Comment.changeset(comment, %{content: new_content})

    Multi.new()
    |> SharedSteps.lock_comment_parent(comment)
    |> Multi.update(:comment, changeset)
    |> Subscriptions.update(comment.entity_type, new_content)
    |> Repo.transaction()
    |> Repo.extract_result(:comment)
    |> case do
      {:ok, comment} ->
        OperatelyWeb.ApiSocket.broadcast!("api:reload_comments:#{comment.entity_id}")
        {:ok, comment}

      {:error, :current, :not_found, _} -> {:error, :not_found}
      error -> error
    end
  end
end
