defmodule Operately.Support.Api.UnpublishedDiscussions do
  import ExUnit.Assertions
  import OperatelyWeb.TurboCase, only: [query: 3, external_query: 4]

  alias Operately.{Access, MessagesFixtures}
  alias Operately.Access.Binding
  alias Operately.Support.Factory
  alias OperatelyWeb.Paths

  # The creator can edit the private parent. The author retains view access through a personal binding.
  def setup(ctx, owner_field, owner) do
    ctx =
      ctx
      |> Factory.add_api_token(:author_token, :author)
      |> Factory.add_api_token(:editor_token, :creator)

    context = Access.get_context!([{owner_field, owner.id}])
    {:ok, binding} = Access.bind_person(context, ctx.author.id, Binding.view_access())

    attrs = [{owner_field, owner.id}]
    draft = MessagesFixtures.message_fixture(ctx.author.id, nil, attrs ++ [state: :draft])
    scheduled = MessagesFixtures.message_fixture(ctx.author.id, nil, attrs ++ [state: :scheduled, scheduled_at: Operately.Time.days_from_now(1)])

    Map.merge(ctx, %{binding: binding, draft: draft, scheduled: scheduled})
  end

  def assert_get_access(ctx, namespace) do
    endpoint = [namespace, :get_discussion]
    for message <- [ctx.draft, ctx.scheduled] do
      id = Paths.message_id(message)
      for {status, result} <- reads(ctx, :author, endpoint, %{id: id}) do
        assert status == 200
        assert result.discussion.id == id
        assert result.discussion.state == Atom.to_string(message.state)
      end

      assert_denied(ctx, :creator, endpoint, %{id: id})
    end

    {:ok, _} = Access.delete_binding(ctx.binding)
    assert_denied(ctx, :author, endpoint, %{id: Paths.message_id(ctx.draft)})
  end

  def assert_list_access(ctx, namespace, inputs, published) do
    endpoint = [namespace, :list_discussions]
    opted_in = Map.put(inputs, :include_my_drafts, true)
    published_id = Paths.message_id(published)

    assert_ids(ctx, :author, endpoint, inputs, [published_id])
    assert_ids(ctx, :creator, endpoint, opted_in, [published_id])
    assert_ids(ctx, :author, endpoint, opted_in, [published_id, Paths.message_id(ctx.draft), Paths.message_id(ctx.scheduled)])

    {:ok, _} = Access.delete_binding(ctx.binding)
    assert_denied(ctx, :author, endpoint, opted_in)
  end

  defp assert_ids(ctx, person, endpoint, inputs, expected) do
    for {status, result} <- reads(ctx, person, endpoint, inputs) do
      assert status == 200
      assert Enum.sort(Enum.map(result.discussions, & &1.id)) == Enum.sort(expected)
    end
  end

  defp assert_denied(ctx, person, endpoint, inputs) do
    for response <- reads(ctx, person, endpoint, inputs) do
      assert {404, _} = response
    end
  end

  defp reads(ctx, person, endpoint, inputs) do
    token = if person == :author, do: ctx.author_token, else: ctx.editor_token
    session = Factory.log_in_person(ctx, person)
    [query(session.conn, endpoint, inputs), external_query(ctx.conn, token, Enum.join(endpoint, "/"), inputs)]
  end
end
