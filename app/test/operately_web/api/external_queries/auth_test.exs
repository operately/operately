defmodule OperatelyWeb.Api.ExternalQueries.AuthTest do
  use OperatelyWeb.TurboCase, async: true

  alias Operately.Access.Binding
  alias Operately.Operations.GroupMemberRemoving
  alias Operately.Support.Factory
  alias OperatelyWeb.Api.ExternalQueries.Coverage
  alias Plug.Conn

  @validation Coverage.validate_specs()
  @query_rows Coverage.build_query_rows(@validation.query_rows)

  describe "query spec coverage" do
    test "all external queries have valid specs" do
      assert Enum.empty?(@validation.missing_rows), "Missing specs: #{inspect(@validation.missing_rows)}"
      assert Enum.empty?(@validation.extra_rows), "Extra specs: #{inspect(@validation.extra_rows)}"
      assert Enum.empty?(@validation.invalid_rows), "Invalid specs: #{inspect(@validation.invalid_rows)}"
      assert length(@validation.query_rows) > 0, "No query specs found"
    end

    for row <- @validation.missing_rows do
      query_name = row.query_name

      test "missing external auth spec for #{query_name}" do
        flunk "Missing external query auth spec for #{unquote(query_name)}"
      end
    end

    for row <- @validation.extra_rows do
      query_name = row.query_name

      test "spec exists for removed query #{query_name}" do
        flunk "External query auth spec exists for unknown query #{unquote(query_name)}"
      end
    end

    for row <- @validation.invalid_rows do
      query_name = row.query_name
      reasons = Enum.join(row.reasons, "; ")

      test "invalid external auth spec for #{query_name}" do
        flunk "Invalid external query auth spec for #{unquote(query_name)}: #{unquote(reasons)}"
      end
    end
  end

  describe "auth scenarios" do
    for row <- @query_rows do
      test "#{row.query_name} / external_without_token", ctx do
        row = unquote(Macro.escape(row))
        ctx = row.setup.(ctx)
        inputs = resolve_inputs(row.inputs, ctx)

        {status, response} = external_query(ctx.conn, nil, row.query_name, inputs)
        assert_unauthorized(status, response)
      end

      test "#{row.query_name} / external_with_session", ctx do
        row = unquote(Macro.escape(row))
        ctx = row.setup.(ctx)
        inputs = resolve_inputs(row.inputs, ctx)
        ctx = Factory.log_in_person(ctx, :creator)

        {status, response} = external_query(ctx.conn, nil, row.query_name, inputs)
        assert_unauthorized(status, response)
      end

      test "#{row.query_name} / internal_with_token", ctx do
        row = unquote(Macro.escape(row))
        ctx = row.setup.(ctx)
        inputs = resolve_inputs(row.inputs, ctx)
        ctx = Factory.add_api_token(ctx, :api_token, :creator, read_only: true)
        conn = Conn.put_req_header(ctx.conn, "authorization", "Bearer #{ctx.api_token}")

        {status, response} = query(conn, row.query_name, inputs)
        assert_internal_api_rejects_token(status, response, row.query_name, :query)
      end

      test "#{row.query_name} / external_read_only_token", ctx do
        row = unquote(Macro.escape(row))
        ctx = row.setup.(ctx)
        inputs = resolve_inputs(row.inputs, ctx)
        ctx = Factory.add_api_token(ctx, :api_token, :creator, read_only: true)

        assert {200, response} = external_query(ctx.conn, ctx.api_token, row.query_name, inputs)
        row.assert_fn.(response, ctx)
      end

      test "#{row.query_name} / external_full_token", ctx do
        row = unquote(Macro.escape(row))
        ctx = row.setup.(ctx)
        inputs = resolve_inputs(row.inputs, ctx)
        ctx = Factory.add_api_token(ctx, :api_token, :creator, read_only: false)

        assert {200, response} = external_query(ctx.conn, ctx.api_token, row.query_name, inputs)
        row.assert_fn.(response, ctx)
      end
    end
  end

  test "a read-only token lists discussion drafts only while the author has space view access", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space, company_permissions: Binding.no_access())
      |> Factory.add_space_member(:author, :space, permissions: :view_access)
      |> Factory.add_messages_board(:messages_board, :space)
      |> Factory.add_api_token(:api_token, :author, read_only: true)

    ctx = Factory.add_draft_message(ctx, :draft, :messages_board, creator: ctx.author)
    draft_id = Paths.message_id(ctx.draft)
    inputs = %{space_id: Paths.space_id(ctx.space), include_my_drafts: true}

    assert {200, %{my_drafts: [%{id: ^draft_id}]}} = external_query(ctx.conn, ctx.api_token, "spaces/list_discussions", inputs)

    assert {:ok, _} = GroupMemberRemoving.run(ctx.creator, ctx.space, ctx.author.id)

    assert {200, %{my_drafts: []}} = external_query(ctx.conn, ctx.api_token, "spaces/list_discussions", inputs)
  end

  defp assert_unauthorized(status, response) do
    assert status == 401
    assert response == "Unauthorized"
  end

  defp assert_internal_api_rejects_token(status, response, endpoint_name, :query) do
    if Map.has_key?(OperatelyWeb.Api.Internal.__queries__(), endpoint_name) do
      assert_unauthorized(status, response)
    else
      assert status == 404
      assert response == "Query not found"
    end
  end

  defp resolve_inputs(inputs, ctx) when is_function(inputs, 1), do: inputs.(ctx)
  defp resolve_inputs(inputs, _ctx) when is_map(inputs), do: inputs
  defp resolve_inputs(nil, _ctx), do: %{}
end
