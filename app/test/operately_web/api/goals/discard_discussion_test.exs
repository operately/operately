defmodule OperatelyWeb.Api.Goals.DiscardDiscussionTest do
  use OperatelyWeb.TurboCase

  alias Operately.Support.Api.UnpublishedDiscussions

  test "requires authentication", ctx do
    assert {401, _} = mutation(ctx.conn, [:goals, :discard_discussion], %{})
  end

  describe "permissions" do
    @table [
      %{company: :no_access, space: :no_access, direct: :no_access, expected: 404},
      %{company: :no_access, space: :no_access, direct: :view_access, expected: 200},
      %{company: :no_access, space: :no_access, direct: :edit_access, expected: 200},
      %{company: :no_access, space: :comment_access, direct: :no_access, expected: 200},
      %{company: :edit_access, space: :no_access, direct: :no_access, expected: 200}
    ]

    tabletest @table do
      test "author with company=#{@test.company}, space=#{@test.space}, goal=#{@test.direct} gets #{@test.expected}", ctx do
        ctx = UnpublishedDiscussions.setup_draft_author(ctx, :goal_id, @test)
        {status, _} = mutation(ctx.conn, [:goals, :discard_discussion], %{id: Paths.message_id(ctx.draft)})
        assert status == @test.expected
        if @test.expected == 200 do
          refute Repo.reload(ctx.draft)
        else
          assert Repo.reload!(ctx.draft).state == :draft
        end
      end
    end

    test "a read-only company prevents the author from discarding a draft", ctx do
      ctx = UnpublishedDiscussions.setup_draft_author(ctx, :goal_id, %{company: :no_access, space: :no_access, direct: :edit_access})
      {:ok, _} = UnpublishedDiscussions.make_company_read_only(ctx.company)

      assert {403, _} = mutation(ctx.conn, [:goals, :discard_discussion], %{id: Paths.message_id(ctx.draft)})
      assert Repo.reload!(ctx.draft).state == :draft
    end
  end

  test "only the owning namespace can discard a scheduled goal discussion", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_goal(:goal, :space)
      |> Factory.add_goal_discussion(:scheduled, :goal, scheduled_at: Operately.Time.days_from_now(1))
      |> Factory.log_in_person(:creator)

    inputs = %{id: Paths.message_id(ctx.scheduled)}
    assert {404, _} = mutation(ctx.conn, [:projects, :discard_discussion], inputs)
    assert {200, _} = mutation(ctx.conn, [:goals, :discard_discussion], inputs)
    assert {404, _} = query(ctx.conn, [:goals, :get_discussion], inputs)
  end
end
