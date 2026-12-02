defmodule OperatelyWeb.Api.Goals.UpdateDiscussionTest do
  use OperatelyWeb.TurboCase

  import Operately.Support.RichText
  import Operately.PeopleFixtures
  import Operately.GroupsFixtures
  import Operately.GoalsFixtures

  alias Operately.Access.Binding
  alias Operately.Support.Api.UnpublishedDiscussions

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:goals, :update_discussion], %{})
    end
  end

  describe "permissions" do
    @table [
      %{company: :no_access,      space: :no_access,      goal: :full_access,    expected: 200},

      %{company: :no_access,      space: :comment_access, goal: :no_access,      expected: 403},
      %{company: :no_access,      space: :edit_access,    goal: :no_access,      expected: 200},
      %{company: :no_access,      space: :full_access,    goal: :no_access,      expected: 200},

      %{company: :comment_access, space: :no_access,      goal: :no_access,      expected: 403},
      %{company: :edit_access,    space: :no_access,      goal: :no_access,      expected: 200},
      %{company: :full_access,    space: :no_access,      goal: :no_access,      expected: 200},
    ]

    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})
      Map.merge(ctx, %{creator: creator})
    end

    tabletest @table do
      test "if caller has levels company=#{@test.company}, space=#{@test.space}, goal=#{@test.goal} on the goal, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        goal = create_goal(ctx, space, @test.company, @test.space, @test.goal)
        discussion = create_discussion(ctx, goal)

        assert {code, res} = request(ctx.conn, discussion)

        assert code == @test.expected

        case @test.expected do
          200 -> assert_discussion_edited(discussion)
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "The requested resource was not found"
        end
      end
    end
  end

  describe "edit_goal_discussion functionality" do
    setup :register_and_log_in_account

    test "edits a goal discussion", ctx do
      goal = create_goal(ctx)
      discussion = create_discussion(ctx, goal)

      assert {200, _} = request(ctx.conn, discussion)
      assert_discussion_edited(discussion)
    end

    test "rejects clearing the title and preserves the discussion", ctx do
      discussion = create_discussion(ctx, create_goal(ctx))
      attrs = %{discussion_id: Paths.message_id(discussion), title: "  ", message: Jason.encode!(rich_text("Changed body"))}

      assert {400, _} = mutation(ctx.conn, [:goals, :update_discussion], attrs)
      saved = Repo.reload!(discussion)
      assert saved.title == discussion.title
      assert saved.body == discussion.body
    end
  end

  test "editors can update a published discussion whose author was removed", ctx do
    ctx = ctx |> Factory.setup() |> Factory.add_space(:space) |> Factory.add_goal(:goal, :space) |> Factory.add_goal_discussion(:discussion, :goal) |> Factory.log_in_person(:creator)
    ctx.discussion |> Ecto.Changeset.change(author_id: nil) |> Repo.update!()

    assert {200, _} = request(ctx.conn, ctx.discussion)
    assert_discussion_edited(ctx.discussion)
    assert is_nil(Repo.reload!(ctx.discussion).author_id)
  end

  test "another editor cannot change, publish, or discard a draft", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_space_member(:author, :space)
      |> Factory.add_goal(:goal, :space, space_access: Binding.no_access(), company_access: Binding.no_access())

    ctx = UnpublishedDiscussions.setup(ctx, :goal_id, ctx.goal)
    UnpublishedDiscussions.assert_other_editor_cannot_write(ctx, :goals, :discussion_id)
  end

  test "external clients can edit a scheduled discussion and publish its draft", ctx do
    ctx = ctx |> Factory.setup() |> Factory.add_space(:space) |> Factory.add_goal(:goal, :space) |> Factory.add_api_token(:token, :creator, read_only: false)
    time = Operately.Time.days_from_now(1) |> DateTime.to_iso8601()
    attrs = %{goal_id: Paths.goal_id(ctx.goal), title: "Planned", message: rich_text("Original", :as_string), scheduled_at: time}
    assert {200, %{discussion: %{state: "scheduled", id: id}}} = external_mutation(ctx.conn, ctx.token, "goals/create_discussion", attrs)

    assert {400, _} = external_mutation(ctx.conn, ctx.token, "goals/create_discussion", Map.put(attrs, :post_as_draft, true))
    assert {400, _} = external_mutation(ctx.conn, ctx.token, "goals/update_discussion", %{discussion_id: id, state: "draft", scheduled_at: time})
    assert {400, _} = external_mutation(ctx.conn, ctx.token, "goals/update_discussion", %{discussion_id: id, scheduled_at: "2020-01-01T00:00:00Z"})
    assert {200, _} = external_mutation(ctx.conn, ctx.token, "goals/update_discussion", %{discussion_id: id, state: "draft"})
    edited = rich_text("Edited", :as_string)
    assert {200, _} = external_mutation(ctx.conn, ctx.token, "goals/update_discussion", %{discussion_id: id, message: edited})
    assert {200, %{discussion: %{id: ^id, state: "draft", scheduled_at: nil, body: ^edited}}} = external_query(ctx.conn, ctx.token, "goals/get_discussion", %{id: id})
    assert {200, %{discussion: %{id: ^id, state: "published"}}} = external_mutation(ctx.conn, ctx.token, "goals/publish_discussion", %{id: id})
  end

  test "external clients can edit and read using the returned discussion ID", ctx do
    ctx = ctx |> Factory.setup() |> Factory.add_space(:space) |> Factory.add_goal(:goal, :space) |> Factory.add_api_token(:token, :creator, read_only: false)
    attrs = %{goal_id: Paths.goal_id(ctx.goal), title: "Original", message: rich_text("Body") |> Jason.encode!()}
    assert {200, %{discussion: discussion}} = external_mutation(ctx.conn, ctx.token, "goals/create_discussion", attrs)
    assert discussion.state == "published"
    assert {200, _} = external_mutation(ctx.conn, ctx.token, "goals/update_discussion", %{discussion_id: discussion.id, title: "Edited", message: attrs.message})
    assert {200, %{discussion: edited}} = external_query(ctx.conn, ctx.token, "goals/get_discussion", %{id: discussion.id})
    assert edited.title == "Edited"
    assert OperatelyWeb.Api.Helpers.decode_id(edited.id) == OperatelyWeb.Api.Helpers.decode_id(discussion.id)
  end

  test "editing by discussion ID still works after the creation activity is removed from the feed", ctx do
    ctx = ctx |> Factory.setup() |> Factory.add_space(:space) |> Factory.add_goal(:goal, :space) |> Factory.add_goal_discussion(:discussion, :goal) |> Factory.log_in_person(:creator)
    activity = Repo.get_by!(Operately.Activities.Activity, action: "goal_discussion_creation")
    Repo.delete!(activity)
    assert {200, %{discussions: [listed]}} = query(ctx.conn, [:goals, :list_discussions], %{goal_id: Paths.goal_id(ctx.goal)})
    assert {200, %{discussion: fetched}} = query(ctx.conn, [:goals, :get_discussion], %{id: listed.id})
    assert fetched.id == Paths.message_id(ctx.discussion)

    attrs = %{discussion_id: Paths.message_id(ctx.discussion), title: "Edited", message: rich_text("Body") |> Jason.encode!()}
    assert {200, _} = mutation(ctx.conn, [:goals, :update_discussion], attrs)
    assert Repo.reload!(ctx.discussion).title == "Edited"
  end

  #
  # Steps
  #

  defp request(conn, discussion) do
    mutation(conn, [:goals, :update_discussion], %{
      discussion_id: Paths.message_id(discussion),
      title: "Edited title",
      message: rich_text("Edited content") |> Jason.encode!(),
    })
  end

  defp assert_discussion_edited(discussion) do
    discussion = Repo.reload!(discussion)

    assert discussion.title == "Edited title"
    assert discussion.body == rich_text("Edited content")
  end

  #
  # Helpers
  #

  defp create_space(ctx) do
    group_fixture(ctx.creator, %{company_id: ctx.company.id, company_permissions: Binding.no_access()})
  end

  defp create_goal(ctx) do
    goal_fixture(ctx.person, %{
      space_id: ctx.company.company_space_id,
      company_access_level: Binding.no_access(),
      space_access_level: Binding.no_access(),
    })
  end

  defp create_goal(ctx, space, company_members_level, space_members_level, goal_member_level) do
    goal_attrs = %{
      space_id: space.id,
      company_access_level: Binding.from_atom(company_members_level),
      space_access_level: Binding.from_atom(space_members_level),
    }

    goal_attrs = if goal_member_level != :no_access do
      Map.merge(goal_attrs, %{reviewer_id: ctx.person.id})
    else
      goal_attrs
    end

    goal = goal_fixture(ctx.creator, goal_attrs)

    if space_members_level != :no_access do
      {:ok, _} = Operately.Groups.add_members(ctx.creator, space.id, [%{
        id: ctx.person.id,
        access_level: Binding.from_atom(space_members_level)
      }])
    end

    Operately.Repo.preload(goal, :access_context)
  end

  defp create_discussion(ctx, goal) do
    {:ok, discussion} = Operately.Operations.DiscussionPosting.run(ctx[:creator] || ctx.person, goal, %{
      title: "Title",
      content: rich_text("Content"),
      send_notifications_to_everyone: false,
      subscriber_ids: []
    })
    discussion
  end
end
