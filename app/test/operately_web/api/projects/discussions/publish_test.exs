defmodule OperatelyWeb.Api.Projects.Discussions.PublishTest do
  use OperatelyWeb.TurboCase

  alias Operately.Support.Api.UnpublishedDiscussions

  test "requires authentication", ctx do
    assert {401, _} = mutation(ctx.conn, [:projects, :publish_discussion], %{})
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
      test "author with company=#{@test.company}, space=#{@test.space}, project=#{@test.direct} gets #{@test.expected}", ctx do
        ctx = UnpublishedDiscussions.setup_draft_author(ctx, :project_id, @test)
        {status, _} = mutation(ctx.conn, [:projects, :publish_discussion], %{id: Paths.message_id(ctx.draft)})
        assert status == @test.expected
        expected_state = if @test.expected == 200, do: :published, else: :draft
        assert Repo.reload!(ctx.draft).state == expected_state
      end
    end

    test "a read-only company prevents the author from publishing a draft", ctx do
      ctx = UnpublishedDiscussions.setup_draft_author(ctx, :project_id, %{company: :no_access, space: :no_access, direct: :edit_access})
      {:ok, _} = UnpublishedDiscussions.make_company_read_only(ctx.company)

      assert {403, _} = mutation(ctx.conn, [:projects, :publish_discussion], %{id: Paths.message_id(ctx.draft)})
      assert Repo.reload!(ctx.draft).state == :draft
    end
  end
end
