defmodule OperatelyWeb.Api.Goals.PublishDiscussionTest do
  use OperatelyWeb.TurboCase

  alias Operately.Support.Api.UnpublishedDiscussions

  test "requires authentication", ctx do
    assert {401, _} = mutation(ctx.conn, [:goals, :publish_discussion], %{})
  end

  describe "permissions" do
    @table [
      %{company: :no_access, space: :no_access, direct: :no_access, expected: 404},
      %{company: :no_access, space: :no_access, direct: :view_access, expected: 403},
      %{company: :no_access, space: :no_access, direct: :edit_access, expected: 200},
      %{company: :no_access, space: :comment_access, direct: :no_access, expected: 403},
      %{company: :no_access, space: :edit_access, direct: :no_access, expected: 200},
      %{company: :edit_access, space: :no_access, direct: :no_access, expected: 200}
    ]

    tabletest @table do
      test "author with company=#{@test.company}, space=#{@test.space}, goal=#{@test.direct} gets #{@test.expected}", ctx do
        ctx = UnpublishedDiscussions.setup_draft_author(ctx, :goal_id, @test)
        {status, _} = mutation(ctx.conn, [:goals, :publish_discussion], %{id: Paths.message_id(ctx.draft)})
        assert status == @test.expected
        expected_state = if @test.expected == 200, do: :published, else: :draft
        assert Repo.reload!(ctx.draft).state == expected_state
      end
    end

    test "a read-only company prevents the author from publishing a draft", ctx do
      ctx = UnpublishedDiscussions.setup_draft_author(ctx, :goal_id, %{company: :no_access, space: :no_access, direct: :edit_access})
      {:ok, _} = UnpublishedDiscussions.make_company_read_only(ctx.company)

      assert {403, _} = mutation(ctx.conn, [:goals, :publish_discussion], %{id: Paths.message_id(ctx.draft)})
      assert Repo.reload!(ctx.draft).state == :draft
    end
  end

  test "a project draft can only be published through the project endpoint", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_discussion(:draft, :project, post_as_draft: true)
      |> Factory.log_in_person(:creator)

    assert {404, _} = mutation(ctx.conn, [:goals, :publish_discussion], %{id: Paths.message_id(ctx.draft)})
    assert Repo.reload!(ctx.draft).state == :draft
  end
end
