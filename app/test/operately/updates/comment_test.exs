defmodule Operately.Updates.CommentTest do
  use Operately.DataCase

  alias Operately.Updates
  alias Operately.Updates.{Comment, Reaction}

  setup ctx, do: Factory.setup(ctx)

  test "deleting one comment removes all its reactions and preserves other targets", ctx do
    deleted = insert_comment(ctx.creator)
    surviving = insert_comment(ctx.creator)
    deleted_reactions = for emoji <- ["👍", "❤️"], do: insert_reaction(ctx.creator, deleted, emoji)
    surviving_reaction = insert_reaction(ctx.creator, surviving, "👍")
    other_entity_reaction = insert_reaction(ctx.creator, deleted.id, :message, "👍")

    assert {:ok, _} = Updates.delete_comment(deleted)

    refute Repo.get(Comment, deleted.id)
    for reaction <- deleted_reactions, do: refute(Repo.get(Reaction, reaction.id))
    assert Repo.get(Comment, surviving.id)
    assert Repo.get(Reaction, surviving_reaction.id)
    assert Repo.get(Reaction, other_entity_reaction.id)
  end

  test "bulk helper removes reactions for every deleted comment and keeps its result", ctx do
    parent_id = Ecto.UUID.generate()
    deleted = for _ <- 1..3, do: insert_comment(ctx.creator, :project_check_in, parent_id)
    reactions = for comment <- deleted, emoji <- ["👍", "❤️"], do: insert_reaction(ctx.creator, comment, emoji)
    surviving = insert_comment(ctx.creator)
    surviving_reaction = insert_reaction(ctx.creator, surviving, "👍")

    assert {3, deleted_ids} = Updates.delete_comments([parent_id])
    assert MapSet.new(deleted_ids) == MapSet.new(Enum.map(deleted, & &1.id))
    for comment <- deleted, do: refute(Repo.get(Comment, comment.id))
    for reaction <- reactions, do: refute(Repo.get(Reaction, reaction.id))
    assert Repo.get(Comment, surviving.id)
    assert Repo.get(Reaction, surviving_reaction.id)
  end

  test "Repo.delete_all removes reactions for every comment parent type", ctx do
    comments = for entity_type <- Comment.entity_types(), do: insert_comment(ctx.creator, entity_type)
    reactions = for comment <- comments, do: insert_reaction(ctx.creator, comment, "👍")
    ids = Enum.map(comments, & &1.id)

    assert {count, _} = Repo.delete_all(from c in Comment, where: c.id in ^ids)
    assert count == length(comments)
    for comment <- comments, do: refute(Repo.get(Comment, comment.id))
    for reaction <- reactions, do: refute(Repo.get(Reaction, reaction.id))
  end

  test "deleting an author cascades to comments and reactions by another person", ctx do
    ctx = Factory.add_company_member(ctx, :author)
    comment = insert_comment(ctx.author)
    reaction = insert_reaction(ctx.creator, comment, "👍")

    assert {:ok, _} = Repo.delete(ctx.author)

    refute Repo.get(Comment, comment.id)
    refute Repo.get(Reaction, reaction.id)
    assert Repo.get(Operately.People.Person, ctx.creator.id)
  end

  test "rolling back a comment deletion retains its reactions", ctx do
    comment = insert_comment(ctx.creator)
    reaction = insert_reaction(ctx.creator, comment, "👍")

    assert {:error, :cancelled} =
             Repo.transaction(fn ->
               Repo.delete!(comment)
               Repo.rollback(:cancelled)
             end)

    assert Repo.get(Comment, comment.id)
    assert Repo.get(Reaction, reaction.id)
  end

  defp insert_comment(author, entity_type \\ :project_check_in, entity_id \\ Ecto.UUID.generate()) do
    Comment.changeset(%{author_id: author.id, entity_type: entity_type, entity_id: entity_id, content: %{"message" => "Comment"}})
    |> Operately.Blobs.Attachments.track(nil)
    |> Repo.insert!()
  end

  defp insert_reaction(author, %Comment{} = comment, emoji), do: insert_reaction(author, comment.id, :comment, emoji)

  defp insert_reaction(author, entity_id, entity_type, emoji) do
    Reaction.changeset(%{person_id: author.id, entity_id: entity_id, entity_type: entity_type, emoji: emoji})
    |> Repo.insert!()
  end
end
