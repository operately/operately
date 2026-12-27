defmodule Operately.Support.Api.UnpublishedDiscussions do
  import ExUnit.Assertions
  import OperatelyWeb.TurboCase.Helpers, only: [query: 3, external_query: 4, mutation: 3, external_mutation: 4]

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

  def setup_draft_author(ctx, owner_field, access) do
    ctx = ctx |> Factory.setup() |> Factory.add_space(:space) |> Factory.add_space_member(:author, :space)
    company = Binding.from_atom(access.company)
    space = Binding.from_atom(access.space)

    ctx =
      case owner_field do
        :project_id -> Factory.add_project(ctx, :owner, :space, company_access_level: company, space_access_level: space)
        :goal_id -> Factory.add_goal(ctx, :owner, :space, company_access: company, space_access: space)
      end

    owner = [{owner_field, ctx.owner.id}]
    context = Access.get_context!(owner)
    {:ok, binding} = Access.bind_person(context, ctx.author.id, Binding.edit_access())
    draft = MessagesFixtures.message_fixture(ctx.author.id, nil, owner ++ [state: :draft])
    {:ok, _} = Access.update_binding(binding, %{access_level: Binding.from_atom(access.direct)})

    ctx |> Map.put(:draft, draft) |> Factory.log_in_person(:author)
  end

  def make_company_read_only(company) do
    {:ok, account} = Operately.Billing.get_or_create_billing_account(company)
    Operately.Billing.update_billing_account(account, %{access_state: :read_only, access_state_reason: :past_due, access_state_started_at: DateTime.utc_now()})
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

  def assert_other_editor_cannot_write(ctx, namespace, update_id_field) do
    ctx = ctx |> Factory.log_in_person(:creator) |> Factory.add_api_token(:write_token, :creator, read_only: false)
    id = Paths.message_id(ctx.draft)

    for {action, inputs} <- [
          {:update_discussion, %{update_id_field => id, title: "Changed"}},
          {:publish_discussion, %{id: id}},
          {:discard_discussion, %{id: id}}
        ] do
      assert {404, _} = mutation(ctx.conn, [namespace, action], inputs)
      assert {404, _} = external_mutation(ctx.conn, ctx.write_token, "#{namespace}/#{action}", inputs)
    end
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
