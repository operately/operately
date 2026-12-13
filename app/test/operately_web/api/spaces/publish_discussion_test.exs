defmodule OperatelyWeb.Api.Spaces.PublishDiscussionTest do
  use OperatelyWeb.TurboCase

  import Ecto.Query, only: [from: 2]

  alias Operately.Access
  alias Operately.Access.Binding
  alias Operately.Activities.Activity
  alias Operately.Messages.Message
  alias Operately.Support.Api.UnpublishedDiscussions
  alias Operately.Support.RichText
  alias OperatelyWeb.Api.Helpers

  setup ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space, company_permissions: Binding.no_access())
      |> Factory.add_space_member(:author, :space, permissions: :edit_access)
      |> Factory.log_in_person(:author)

    assert {200, %{discussion: %{id: id, state: "draft"}}} =
             mutation(ctx.conn, [:spaces, :create_discussion], %{
               space_id: Paths.space_id(ctx.space),
               title: "Draft discussion",
               body: RichText.rich_text("Draft content", :as_string),
               post_as_draft: true
             })

    {:ok, draft_id} = Helpers.decode_id(id)
    Map.put(ctx, :draft, Repo.get!(Message, draft_id))
  end

  test "an author who loses edit access cannot publish a draft", ctx do
    context = Access.get_context!(group_id: ctx.space.id)
    binding = Access.get_binding(context, person_id: ctx.author.id)
    {:ok, _} = Access.update_binding(binding, %{access_level: Binding.view_access()})

    assert {403, _} = publish(ctx.conn, ctx.draft)
    assert_draft_intact(ctx.draft)
  end

  test "an author with edit access cannot publish a draft in a read-only company", ctx do
    {:ok, _} = UnpublishedDiscussions.make_company_read_only(ctx.company)

    assert {403, _} = publish(ctx.conn, ctx.draft)
    assert_draft_intact(ctx.draft)
  end

  test "an inaccessible discussion returns not found in a read-only company", ctx do
    ctx = ctx |> Factory.add_company_member(:outsider) |> Factory.log_in_person(:outsider)
    {:ok, _} = UnpublishedDiscussions.make_company_read_only(ctx.company)

    assert {404, _} = publish(ctx.conn, ctx.draft)
    assert_draft_intact(ctx.draft)
  end

  test "an author with edit access in a writable company publishes a draft once", ctx do
    id = Paths.message_id(ctx.draft)

    assert {200, %{discussion: %{id: ^id, state: "published"}}} = publish(ctx.conn, ctx.draft)
    assert %{state: :published, published_at: %DateTime{}} = Repo.reload!(ctx.draft)

    assert {403, _} = publish(ctx.conn, ctx.draft)
    assert publication_count(ctx.draft) == 1
  end

  test "an editor cannot publish another author's draft", ctx do
    ctx = ctx |> Factory.add_space_member(:editor, :space) |> Factory.log_in_person(:editor)

    assert {403, _} = publish(ctx.conn, ctx.draft)
    assert_draft_intact(ctx.draft)
  end

  defp publish(conn, draft) do
    mutation(conn, [:spaces, :publish_discussion], %{id: Paths.message_id(draft)})
  end

  defp assert_draft_intact(draft) do
    assert %{state: :draft, title: title, body: body, published_at: nil} = Repo.reload!(draft)
    assert title == draft.title
    assert body == draft.body
    assert publication_count(draft) == 0
  end

  defp publication_count(draft) do
    query = from(a in Activity, where: a.action == "discussion_posting" and a.content["discussion_id"] == ^draft.id)
    Repo.aggregate(query, :count)
  end
end
