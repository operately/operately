defmodule Operately.Operations.CommentEditing do
  alias Ecto.Multi
  alias Operately.Updates.Comment
  alias Operately.Operations.CommentEditing.Subscriptions
  alias Operately.Repo.Locking
  alias Operately.Repo

  def run(author, comment, new_content) do
    changeset = Comment.changeset(comment, %{content: new_content}) |> Operately.Blobs.Attachments.track(author)

    Multi.new()
    |> Locking.lock_comment_parent(comment)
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
