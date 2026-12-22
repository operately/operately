defmodule OperatelyWeb.Api.GoalsTest do
  alias Ecto.Adapters.SQL.Sandbox
  alias Operately.Support.RichText
  alias Operately.ContextualDates.Timeframe
  alias Operately.Access
  alias Operately.Access.Binding
  alias Operately.Activities.Activity
  alias Operately.Goals.Target

  use OperatelyWeb.TurboCase

  import Ecto.Query, only: [from: 2]
  import Operately.PeopleFixtures
  import Operately.GoalsFixtures
  import Operately.GroupsFixtures

  @full_access_table [
    %{company: :no_access,      space: :no_access,      goal: :no_access,      expected: 404},
    %{company: :no_access,      space: :no_access,      goal: :comment_access, expected: 403},
    %{company: :no_access,      space: :no_access,      goal: :edit_access,    expected: 403},
    %{company: :no_access,      space: :no_access,      goal: :full_access,    expected: 200},

    %{company: :no_access,      space: :comment_access, goal: :no_access,      expected: 403},
    %{company: :no_access,      space: :edit_access,    goal: :no_access,      expected: 403},
    %{company: :no_access,      space: :full_access,    goal: :no_access,      expected: 200},

    %{company: :comment_access, space: :no_access,      goal: :no_access,      expected: 403},
    %{company: :edit_access,    space: :no_access,      goal: :no_access,      expected: 403},
    %{company: :full_access,    space: :no_access,      goal: :no_access,      expected: 200},
  ]

  @edit_access_table [
    %{company: :no_access,      space: :no_access,      goal: :no_access,      expected: 404},
    %{company: :no_access,      space: :no_access,      goal: :comment_access, expected: 403},
    %{company: :no_access,      space: :no_access,      goal: :edit_access,    expected: 200},
    %{company: :no_access,      space: :no_access,      goal: :full_access,    expected: 200},

    %{company: :no_access,      space: :comment_access, goal: :no_access,      expected: 403},
    %{company: :no_access,      space: :edit_access,    goal: :no_access,      expected: 200},
    %{company: :no_access,      space: :full_access,    goal: :no_access,      expected: 200},

    %{company: :comment_access, space: :no_access,      goal: :no_access,      expected: 403},
    %{company: :edit_access,    space: :no_access,      goal: :no_access,      expected: 200},
    %{company: :full_access,    space: :no_access,      goal: :no_access,      expected: 200},
  ]

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:marketing)
    |> Factory.add_goal(:goal, :marketing)
  end

  describe "company member boundaries" do
    setup ctx do
      ctx
      |> Factory.add_company_member(:new_member)
      |> Factory.log_in_person(:creator)
      |> Factory.add_api_token(:write_token, :creator, read_only: false)
    end

    for endpoint <- [:update_champion, :update_reviewer, :create_access_members, :update_access_member] do
      @endpoint endpoint

      test "#{@endpoint} rejects a foreign person without changing goal access", ctx do
        foreign_person = Factory.setup(%{}).creator
        assert {:error, :not_found} = Operately.Goals.Goal.get(foreign_person, id: ctx.goal.id)
        before = goal_access_snapshot(ctx.goal)
        inputs = goal_boundary_inputs(@endpoint, ctx.goal.id, foreign_person.id, ctx.new_member.id)

        assert {400, _} = mutation(ctx.conn, [:goals, @endpoint], inputs)
        assert goal_access_snapshot(ctx.goal) == before
        assert {400, _} = external_mutation(ctx.conn, ctx.write_token, "goals/#{@endpoint}", inputs)
        assert goal_access_snapshot(ctx.goal) == before
      end
    end

    test "rejects a foreign goal even when the caller already has full access", ctx do
      foreign = %{} |> Factory.setup() |> Factory.add_space(:space) |> Factory.add_goal(:goal, :space)
      context = Access.get_context!(goal_id: foreign.goal.id)
      {:ok, _} = Access.bind_person(context, ctx.creator.id, Binding.full_access())
      assert {:ok, _} = Operately.Goals.Goal.get(ctx.creator, id: foreign.goal.id)
      before = goal_access_snapshot(foreign.goal)

      for endpoint <- [:update_champion, :update_reviewer, :create_access_members, :update_access_member] do
        inputs = goal_boundary_inputs(endpoint, foreign.goal.id, ctx.creator.id, ctx.new_member.id)
        assert {404, _} = mutation(ctx.conn, [:goals, endpoint], inputs)
        assert goal_access_snapshot(foreign.goal) == before
      end
    end
  end

  defp goal_boundary_inputs(:update_champion, goal_id, person_id, _member_id), do: %{goal_id: goal_id, champion_id: person_id}
  defp goal_boundary_inputs(:update_reviewer, goal_id, person_id, _member_id), do: %{goal_id: goal_id, reviewer_id: person_id}
  defp goal_boundary_inputs(:update_access_member, goal_id, person_id, _member_id), do: %{goal_id: goal_id, person_id: person_id, access_level: Binding.edit_access()}

  defp goal_boundary_inputs(:create_access_members, goal_id, person_id, member_id) do
    %{goal_id: goal_id, members: [%{id: member_id, access_level: Binding.edit_access()}, %{id: person_id, access_level: Binding.edit_access()}]}
  end

  defp goal_access_snapshot(goal) do
    context = Access.get_context!(goal_id: goal.id)

    %{
      goal: Repo.reload(goal),
      bindings: Repo.all(from(b in Binding, where: b.context_id == ^context.id, order_by: b.id)),
      activities: Repo.aggregate(Activity, :count),
      subscriptions: Repo.aggregate(Operately.Notifications.Subscription, :count),
      memberships: Repo.aggregate(Operately.Access.GroupMembership, :count)
    }
  end

  describe "goals/update_parent_goal destination authorization" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.add_company_member(:actor)
      |> Factory.add_space(:source_space, company_permissions: Binding.edit_access())
      |> Factory.add_goal(:source_goal, :source_space, champion: :actor, reviewer: :actor)
      |> Factory.add_project(:source_project, :source_space)
      |> Factory.log_in_person(:actor)
    end

    for destination <- [:foreign, :foreign_accessible, :inaccessible, :missing] do
      @destination destination

      test "rejects #{@destination} parent before writes", ctx do
        destination_id =
          case @destination do
            scope when scope in [:foreign, :foreign_accessible] ->
              foreign = %{} |> Factory.setup() |> Factory.add_space(:space) |> Factory.add_goal(:goal, :space)

              if scope == :foreign_accessible do
                context = Operately.Access.get_context!(goal_id: foreign.goal.id)
                {:ok, _} = Operately.Access.bind_person(context, ctx.actor.id, Binding.view_access())
              end

              foreign.goal.id

            :inaccessible ->
              other = ctx |> Factory.add_goal(:private_goal, :source_space, company_access: Binding.no_access(), space_access: Binding.no_access())
              other.private_goal.id

            :missing ->
              Ecto.UUID.generate()
          end

        counts = Enum.map([Operately.Goals.Goal, Operately.Projects.Project, Operately.Activities.Activity, Operately.Notifications.SubscriptionList], &Repo.aggregate(&1, :count))

        ctx = Factory.add_api_token(ctx, :destination_token, :actor, read_only: false)
        assert {404, _} = mutation(ctx.conn, [:goals, :update_parent_goal], %{goal_id: ctx.source_goal.id, parent_goal_id: destination_id})
        assert {404, _} = external_mutation(ctx.conn, ctx.destination_token, "goals/update_parent_goal", %{goal_id: ctx.source_goal.id, parent_goal_id: destination_id})

        assert Repo.reload(ctx.source_goal).parent_goal_id == nil
        assert Repo.reload(ctx.source_project).goal_id == nil
        assert Enum.map([Operately.Goals.Goal, Operately.Projects.Project, Operately.Activities.Activity, Operately.Notifications.SubscriptionList], &Repo.aggregate(&1, :count)) == counts
      end
    end

    test "rejects self-parenting and descendant parents", ctx do
      ctx = ctx |> Factory.add_goal(:child, :source_space, parent_goal: :source_goal) |> Factory.add_goal(:grandchild, :source_space, parent_goal: :child)
      activities = Repo.aggregate(Operately.Activities.Activity, :count)

      for parent <- [ctx.source_goal, ctx.child, ctx.grandchild] do
        assert {400, _} = mutation(ctx.conn, [:goals, :update_parent_goal], %{goal_id: ctx.source_goal.id, parent_goal_id: parent.id})
        assert Repo.reload(ctx.source_goal).parent_goal_id == nil
        assert Repo.aggregate(Operately.Activities.Activity, :count) == activities
      end
    end

    test "accepts a visible parent in the same company", ctx do
      ctx = Factory.add_goal(ctx, :visible_parent, :source_space, company_access: Binding.view_access(), space_access: Binding.no_access())
      destination_id = ctx.visible_parent.id
      assert {200, _} = mutation(ctx.conn, [:goals, :update_parent_goal], %{goal_id: ctx.source_goal.id, parent_goal_id: destination_id})
    end
  end

  describe "count children" do
    test "it requires authentication", ctx do
      assert {401, _} = query(ctx.conn, [:goals, :count_children], %{})
    end

    test "it requires an id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = query(ctx.conn, [:goals, :count_children], %{})
      assert res.message == "Missing required fields: id"
    end

    test "it returns 404 if the goal does not exist", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {404, _} = query(ctx.conn, [:goals, :count_children], %{
        id: Ecto.UUID.generate()
      })
    end

    test "it returns counts for goal", ctx do
      ctx =
        ctx
        |> Factory.add_goal_discussion(:discussion1, :goal)
        |> Factory.add_goal_discussion(:discussion2, :goal)
        |> Factory.add_goal_update(:check_in1, :goal, :creator)
        |> Factory.fetch_default_goal_resource_hub(:hub, :goal)
        |> Factory.add_folder(:folder, :hub)
        |> Factory.add_document(:doc1, :hub)
        |> Factory.add_file(:file1, :hub)
        |> Factory.add_link(:link1, :hub)
        |> Factory.add_document(:nested_doc, :hub, folder: :folder)
        |> Factory.log_in_person(:creator)

      assert {200, res} = query(ctx.conn, [:goals, :count_children], %{
        id: Paths.goal_id(ctx.goal)
      })

      assert res.children_count.discussions_count == 2
      assert res.children_count.check_ins_count == 1
      assert res.children_count.docs_and_files_count == 4
    end

    test "it returns 0 counts when goal has no children", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = query(ctx.conn, [:goals, :count_children], %{
        id: Paths.goal_id(ctx.goal)
      })

      assert res.children_count.discussions_count == 0
      assert res.children_count.check_ins_count == 0
      assert res.children_count.docs_and_files_count == 0
    end

    test "it counts own drafts but excludes other people's drafts", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:other_member, :marketing)
        |> Factory.fetch_default_goal_resource_hub(:hub, :goal)
        |> Factory.add_document(:published, :hub)
        |> Factory.add_document(:own_draft, :hub, state: :draft)
        |> Factory.add_document(:other_draft, :hub, author: :other_member, state: :draft)
        |> Factory.log_in_person(:creator)

      assert {200, res} = query(ctx.conn, [:goals, :count_children], %{
        id: Paths.goal_id(ctx.goal)
      })

      assert res.children_count.docs_and_files_count == 2

      ctx = Factory.log_in_person(ctx, :other_member)

      assert {200, other_res} = query(ctx.conn, [:goals, :count_children], %{
        id: Paths.goal_id(ctx.goal)
      })

      assert other_res.children_count.docs_and_files_count == 2
    end
  end

  describe "update access levels" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:goals, :update_access_levels], %{})
    end

    test "it requires a goal_id and access_levels", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:goals, :update_access_levels], %{})
      assert res.message == "Missing required fields: goal_id, access_levels"
    end

    test "it updates access levels", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      inputs = %{
        goal_id: Paths.goal_id(ctx.goal),
        access_levels: %{
          company: 0,
          space: 100
        }
      }

      assert {200, res} = mutation(ctx.conn, [:goals, :update_access_levels], inputs)
      assert res.success == true
      assert goal_binding(ctx.goal, company_id: ctx.company.id).access_level == Binding.no_access()
      assert goal_binding(ctx.goal, group_id: ctx.marketing.id).access_level == Binding.full_access()
    end

    for kind <- [:company, :space] do
      @kind kind

      test "a missing #{@kind} binding returns 404 without changing any grants", ctx do
        ctx = Factory.log_in_person(ctx, :creator)
        groups = %{company: [company_id: ctx.company.id], space: [group_id: ctx.marketing.id]}
        Repo.delete!(goal_binding(ctx.goal, groups[@kind]))
        before = goal_access_snapshot(ctx.goal)

        inputs = %{goal_id: ctx.goal.id, access_levels: %{company: Binding.edit_access(), space: Binding.full_access()}}

        log =
          ExUnit.CaptureLog.capture_log(fn ->
            assert mutation(ctx.conn, [:goals, :update_access_levels], inputs) == not_found_response()
          end)

        assert log =~ "Missing #{@kind} binding for goal #{ctx.goal.id}"
        assert goal_access_snapshot(ctx.goal) == before
      end
    end

    test "requires full access before checking for missing bindings", ctx do
      ctx = ctx |> Factory.add_company_member(:editor) |> Factory.log_in_person(:editor)
      context = Access.get_context!(goal_id: ctx.goal.id)
      {:ok, _} = Access.bind_person(context, ctx.editor.id, Binding.edit_access())
      Repo.delete!(goal_binding(ctx.goal, group_id: ctx.marketing.id))
      before = goal_access_snapshot(ctx.goal)

      inputs = %{goal_id: ctx.goal.id, access_levels: %{company: Binding.edit_access(), space: Binding.full_access()}}
      assert {403, _} = mutation(ctx.conn, [:goals, :update_access_levels], inputs)
      assert goal_access_snapshot(ctx.goal) == before
    end
  end

  describe "update access levels - permissions" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})
      Map.merge(ctx, %{creator: creator})
    end

    tabletest @full_access_table do
      test "if caller has levels company=#{@test.company}, space=#{@test.space}, goal=#{@test.goal} on the goal, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        goal = create_goal(ctx, space, @test.company, @test.space, @test.goal)

        assert {code, res} = mutation(ctx.conn, [:goals, :update_access_levels], %{
          goal_id: Paths.goal_id(goal),
          access_levels: %{company: 0, space: 100}
        })
        assert code == @test.expected

        case @test.expected do
          200 -> assert res.success == true
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "Goal not found"
        end
      end
    end
  end

  describe "list access members" do
    test "it requires authentication", ctx do
      assert {401, _} = query(ctx.conn, [:goals, :list_access_members], %{})
    end

    test "it requires a goal_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = query(ctx.conn, [:goals, :list_access_members], %{})
      assert res.message == "Missing required fields: goal_id"
    end

    test "it returns 404 if the goal does not exist", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      goal_id = Ecto.UUID.generate() |> Paths.goal_id()
      assert {404, res} = query(ctx.conn, [:goals, :list_access_members], %{goal_id: goal_id})
      assert res.message == "Goal not found"
    end

    test "it requires access level editing permissions", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:editor, :marketing)
        |> Factory.log_in_person(:editor)

      assert {403, _} = query(ctx.conn, [:goals, :list_access_members], %{goal_id: Paths.goal_id(ctx.goal)})
    end

    test "it returns people with direct access", ctx do
      ctx =
        ctx
        |> Factory.add_company_member(:member)
        |> Factory.log_in_person(:creator)

      context = Access.get_context!(goal_id: ctx.goal.id)
      {:ok, _} = Access.bind_person(context, ctx.member.id, Binding.edit_access())

      assert {200, res} = query(ctx.conn, [:goals, :list_access_members], %{goal_id: Paths.goal_id(ctx.goal)})

      assert_includes_person(res.people, ctx.member.id, :edit_access)
      assert_includes_person(res.people, ctx.creator.id, :full_access)
    end

    test "returns people with direct access bindings including champion and reviewer", ctx do
      ctx =
        ctx
        |> Factory.add_space(:space)
        |> Factory.add_company_member(:member)
        |> Factory.add_company_member(:champion)
        |> Factory.add_company_member(:reviewer)
        |> Factory.add_goal(:goal_with_roles, :space, champion: :champion, reviewer: :reviewer)
        |> Factory.log_in_person(:champion)

      context = Access.get_context!(goal_id: ctx.goal_with_roles.id)
      {:ok, _} = Access.bind_person(context, ctx.member.id, Binding.edit_access())

      assert {200, res} = query(ctx.conn, [:goals, :list_access_members], %{goal_id: Paths.goal_id(ctx.goal_with_roles)})

      assert length(res.people) == 4
      assert_includes_person(res.people, ctx.creator.id, :full_access)
      assert_includes_person(res.people, ctx.champion.id, :full_access)
      assert_includes_person(res.people, ctx.reviewer.id, :full_access)
      assert_includes_person(res.people, ctx.member.id, :edit_access)
    end
  end

  describe "create access members" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:goals, :create_access_members], %{})
    end

    test "it requires a goal_id and members", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:goals, :create_access_members], %{})
      assert res.message == "Missing required fields: goal_id, members"
    end

    test "it requires access level editing permissions", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:editor, :marketing)
        |> Factory.add_company_member(:member)
        |> Factory.log_in_person(:editor)

      assert {403, _} =
               mutation(ctx.conn, [:goals, :create_access_members], %{
                 goal_id: Paths.goal_id(ctx.goal),
                 members: [%{id: Paths.person_id(ctx.member), access_level: Binding.edit_access()}]
               })

      refute direct_binding(ctx.goal, ctx.member)
    end

    test "it adds access members", ctx do
      ctx =
        ctx
        |> Factory.add_company_member(:member)
        |> Factory.log_in_person(:creator)

      assert {200, res} =
               mutation(ctx.conn, [:goals, :create_access_members], %{
                 goal_id: Paths.goal_id(ctx.goal),
                 members: [%{id: Paths.person_id(ctx.member), access_level: Binding.edit_access()}]
               })

      assert res.success == true
      assert_binding_access(ctx.goal, ctx.member, Binding.edit_access())
    end
  end

  describe "create access members - permissions" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})
      member = person_fixture(%{company_id: ctx.company.id})
      Map.merge(ctx, %{creator: creator, member: member})
    end

    tabletest @full_access_table do
      test "if caller has levels company=#{@test.company}, space=#{@test.space}, goal=#{@test.goal} on the goal, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        goal = create_goal(ctx, space, @test.company, @test.space, @test.goal)

        assert {code, res} = mutation(ctx.conn, [:goals, :create_access_members], %{
          goal_id: Paths.goal_id(goal),
          members: [%{id: Paths.person_id(ctx.member), access_level: Binding.edit_access()}]
        })
        assert code == @test.expected

        case @test.expected do
          200 -> assert res.success == true
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "Goal not found"
        end
      end
    end
  end

  describe "update access member" do
    setup ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:editor, :marketing)
        |> Factory.add_company_member(:member)

      context = Access.get_context!(goal_id: ctx.goal.id)
      {:ok, _} = Access.bind_person(context, ctx.member.id, Binding.view_access())

      {:ok, ctx}
    end

    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:goals, :update_access_member], %{})
    end

    test "it requires a goal_id, person_id and access_level", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:goals, :update_access_member], %{})
      assert res.message == "Missing required fields: goal_id, person_id, access_level"
    end

    test "it requires access level editing permissions", ctx do
      ctx = Factory.log_in_person(ctx, :editor)

      assert {403, _} =
               mutation(ctx.conn, [:goals, :update_access_member], %{
                 goal_id: Paths.goal_id(ctx.goal),
                 person_id: Paths.person_id(ctx.member),
                 access_level: Binding.edit_access()
               })
    end

    test "it updates the access level", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert_binding_access(ctx.goal, ctx.member, Binding.view_access())

      assert {200, res} =
               mutation(ctx.conn, [:goals, :update_access_member], %{
                 goal_id: Paths.goal_id(ctx.goal),
                 person_id: Paths.person_id(ctx.member),
                 access_level: Binding.edit_access()
               })

      assert res.success == true
      assert_binding_access(ctx.goal, ctx.member, Binding.edit_access())
    end
  end

  describe "update access member - permissions" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})
      member = person_fixture(%{company_id: ctx.company.id})
      Map.merge(ctx, %{creator: creator, member: member})
    end

    tabletest @full_access_table do
      test "if caller has levels company=#{@test.company}, space=#{@test.space}, goal=#{@test.goal} on the goal, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        goal = create_goal(ctx, space, @test.company, @test.space, @test.goal)

        context = Access.get_context!(goal_id: goal.id)
        {:ok, _} = Access.bind_person(context, ctx.member.id, Binding.view_access())

        assert {code, res} = mutation(ctx.conn, [:goals, :update_access_member], %{
          goal_id: Paths.goal_id(goal),
          person_id: Paths.person_id(ctx.member),
          access_level: Binding.edit_access()
        })
        assert code == @test.expected

        case @test.expected do
          200 -> assert res.success == true
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "Goal not found"
        end
      end
    end
  end

  describe "delete access member" do
    setup ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:editor, :marketing)
        |> Factory.add_company_member(:member)

      context = Access.get_context!(goal_id: ctx.goal.id)
      {:ok, _} = Access.bind_person(context, ctx.member.id, Binding.comment_access())

      {:ok, ctx}
    end

    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:goals, :delete_access_member], %{})
    end

    test "it requires a goal_id and person_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:goals, :delete_access_member], %{})
      assert res.message == "Missing required fields: goal_id, person_id"
    end

    test "it requires access level editing permissions", ctx do
      ctx = Factory.log_in_person(ctx, :editor)

      assert {403, _} =
               mutation(ctx.conn, [:goals, :delete_access_member], %{
                 goal_id: Paths.goal_id(ctx.goal),
                 person_id: Paths.person_id(ctx.member)
               })
    end

    test "it deletes the access member", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} =
               mutation(ctx.conn, [:goals, :delete_access_member], %{
                 goal_id: Paths.goal_id(ctx.goal),
                 person_id: Paths.person_id(ctx.member)
               })

      assert res.success == true
      refute direct_binding(ctx.goal, ctx.member)
    end
  end

  describe "delete access member - permissions" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})
      member = person_fixture(%{company_id: ctx.company.id})
      Map.merge(ctx, %{creator: creator, member: member})
    end

    tabletest @full_access_table do
      test "if caller has levels company=#{@test.company}, space=#{@test.space}, goal=#{@test.goal} on the goal, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        goal = create_goal(ctx, space, @test.company, @test.space, @test.goal)

        context = Access.get_context!(goal_id: goal.id)
        {:ok, _} = Access.bind_person(context, ctx.member.id, Binding.comment_access())

        assert {code, res} = mutation(ctx.conn, [:goals, :delete_access_member], %{
          goal_id: Paths.goal_id(goal),
          person_id: Paths.person_id(ctx.member)
        })
        assert code == @test.expected

        case @test.expected do
          200 -> assert res.success == true
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "Goal not found"
        end
      end
    end
  end

  describe "destination space authorization" do
    setup ctx do
      ctx
      |> Factory.add_company_member(:actor)
      |> Factory.add_space(:source_space)
      |> Factory.add_goal(:source_goal, :source_space, champion: :actor, reviewer: :actor)
      |> Factory.log_in_person(:actor)
    end

    for destination <- [:foreign, :inaccessible, :view_only, :missing] do
      @destination destination

      test "rejects #{@destination} space before writes", ctx do
        destination_id =
          case @destination do
            :foreign ->
              foreign = %{} |> Factory.setup() |> Factory.add_space(:space)
              foreign.space.id

            :missing ->
              Ecto.UUID.generate()

            scope ->
              access = if scope == :view_only, do: Binding.view_access(), else: Binding.no_access()
              Factory.add_space(ctx, :destination, company_permissions: access).destination.id
          end

        activities = Repo.aggregate(Activity, :count)
        expected = if @destination == :view_only, do: 403, else: 404
        ctx = Factory.add_api_token(ctx, :destination_token, :actor, read_only: false)
        assert {^expected, _} = mutation(ctx.conn, [:goals, :update_space], %{goal_id: ctx.source_goal.id, space_id: destination_id})
        assert {^expected, _} = external_mutation(ctx.conn, ctx.destination_token, "goals/update_space", %{goal_id: ctx.source_goal.id, space_id: destination_id})
        assert Repo.reload(ctx.source_goal).group_id == ctx.source_space.id
        assert Repo.aggregate(Activity, :count) == activities
      end
    end

    test "accepts a destination with edit access", ctx do
      ctx =
        ctx
        |> Factory.add_space(:destination, company_permissions: Binding.edit_access())
        |> Factory.add_goal_discussion(:discussion, :source_goal)

      assert Repo.get_by!(Operately.Search.Entry, source_type: :discussion, source_id: ctx.discussion.id).space_id == ctx.source_space.id
      assert {200, _} = mutation(ctx.conn, [:goals, :update_space], %{goal_id: ctx.source_goal.id, space_id: ctx.destination.id})
      assert Repo.reload(ctx.source_goal).group_id == ctx.destination.id
      assert Repo.get_by!(Operately.Search.Entry, source_type: :discussion, source_id: ctx.discussion.id).space_id == ctx.destination.id
    end
  end

  describe "update space" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:goals, :update_space], %{})
    end

    test "it requires a goal_id and space_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:goals, :update_space], %{})
      assert res.message == "Missing required fields: goal_id, space_id"
    end

    test "it does no action if the space didn't change", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      space = Repo.preload(ctx.goal, [:group]).group

      inputs = %{
        goal_id: Paths.goal_id(ctx.goal),
        space_id: Paths.space_id(space)
      }

      assert {200, res} = mutation(ctx.conn, [:goals, :update_space], inputs)
      assert res.success == true
    end

    test "moving preserves space member and manager access and allows subsequent access changes", ctx do
      ctx = Factory.add_space(ctx, :product)
      ctx = Factory.log_in_person(ctx, :creator)
      members = goal_binding(ctx.goal, group_id: ctx.marketing.id)
      managers = goal_binding(ctx.goal, group_id: ctx.marketing.id, tag: :full_access)

      inputs = %{
        goal_id: Paths.goal_id(ctx.goal),
        space_id: Paths.space_id(ctx.product)
      }

      assert {200, res} = mutation(ctx.conn, [:goals, :update_space], inputs)
      assert res.success == true

      ctx = Factory.reload(ctx, :goal)
      assert ctx.goal.group_id == ctx.product.id
      refute goal_binding(ctx.goal, group_id: ctx.marketing.id)
      refute goal_binding(ctx.goal, group_id: ctx.marketing.id, tag: :full_access)
      assert goal_binding(ctx.goal, group_id: ctx.product.id).access_level == members.access_level
      assert goal_binding(ctx.goal, group_id: ctx.product.id, tag: :full_access).access_level == managers.access_level

      levels = %{company: Binding.no_access(), space: Binding.edit_access()}
      assert {200, %{success: true}} = mutation(ctx.conn, [:goals, :update_access_levels], %{goal_id: ctx.goal.id, access_levels: levels})
      assert goal_binding(ctx.goal, company_id: ctx.company.id).access_level == levels.company
      assert goal_binding(ctx.goal, group_id: ctx.product.id).access_level == levels.space
    end

    test "a permission change waiting on a move cannot use the old space manager's access", %{conn: conn} do
      # Both connections need to see the goal before the move starts.
      Sandbox.unboxed_run(Repo, fn ->
        ctx =
          Factory.setup(%{conn: conn})
          |> Factory.add_space(:source)
          |> Factory.add_space(:destination)
          |> Factory.add_space_member(:manager, :source, permissions: :full_access)
          |> Factory.add_goal(:goal, :source, company_access: Binding.view_access(), space_access: Binding.comment_access())

        try do
          mover = Factory.log_in_person(ctx, :creator)
          manager = Factory.log_in_person(ctx, :manager)
          assert Operately.Goals.Goal.get!(ctx.manager, id: ctx.goal.id).request_info.access_level == Binding.full_access()

          {:ok, pending} =
            Repo.transaction(fn ->
              assert {200, _} = mutation(mover.conn, [:goals, :update_space], %{goal_id: ctx.goal.id, space_id: ctx.destination.id})
              start_waiting_access_change(manager.conn, ctx.goal.id)
            end)

          assert {403, _} = Task.await(pending)
          assert goal_binding(ctx.goal, company_id: ctx.company.id).access_level == Binding.view_access()
          assert goal_binding(ctx.goal, group_id: ctx.destination.id).access_level == Binding.comment_access()
        after
          Repo.delete!(ctx.company)
          Repo.delete!(ctx.account)
          Repo.delete!(Repo.get!(Operately.People.Account, ctx.manager.account_id))
        end
      end)
    end

    test "a missing space manager binding rolls back the move and records no activity", ctx do
      ctx = ctx |> Factory.add_space(:product) |> Factory.log_in_person(:creator)
      Repo.delete!(goal_binding(ctx.goal, group_id: ctx.marketing.id, tag: :full_access))
      before = goal_access_snapshot(ctx.goal)

      assert mutation(ctx.conn, [:goals, :update_space], %{goal_id: ctx.goal.id, space_id: ctx.product.id}) == not_found_response()
      assert goal_access_snapshot(ctx.goal) == before
    end
  end

  describe "update space - permissions" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})
      Map.merge(ctx, %{creator: creator})
    end

    tabletest @full_access_table do
      test "if caller has levels company=#{@test.company}, space=#{@test.space}, goal=#{@test.goal} on the goal, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        goal = create_goal(ctx, space, @test.company, @test.space, @test.goal)
        new_space = group_fixture(ctx.creator, %{company_id: ctx.company.id, company_permissions: Binding.edit_access()})

        assert {code, res} = mutation(ctx.conn, [:goals, :update_space], %{
          goal_id: Paths.goal_id(goal),
          space_id: Paths.space_id(new_space)
        })
        assert code == @test.expected

        case @test.expected do
          200 -> assert res.success == true
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "Goal not found"
        end
      end
    end
  end

  describe "update parent goal" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:goals, :update_parent_goal], %{})
    end

    test "it requires a goal_id and parent_goal_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:goals, :update_parent_goal], %{})
      assert res.message == "Missing required fields: goal_id, parent_goal_id"
    end

    test "it updates the parent goal", ctx do
      ctx = Factory.add_goal(ctx, :parent_goal, :marketing)
      ctx = Factory.log_in_person(ctx, :creator)

      inputs = %{
        goal_id: Paths.goal_id(ctx.goal),
        parent_goal_id: Paths.goal_id(ctx.parent_goal)
      }

      assert {200, res} = mutation(ctx.conn, [:goals, :update_parent_goal], inputs)
      assert res.success == true

      ctx = Factory.reload(ctx, :goal)
      assert ctx.goal.parent_goal_id == ctx.parent_goal.id
    end

    test "it can remove the parent goal", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      inputs = %{
        goal_id: Paths.goal_id(ctx.goal),
        parent_goal_id: nil
      }

      assert {200, res} = mutation(ctx.conn, [:goals, :update_parent_goal], inputs)
      assert res.success == true

      ctx = Factory.reload(ctx, :goal)
      assert ctx.goal.parent_goal_id == nil
    end
  end

  describe "update parent goal - permissions" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})
      Map.merge(ctx, %{creator: creator})
    end

    tabletest @edit_access_table do
      test "if caller has levels company=#{@test.company}, space=#{@test.space}, goal=#{@test.goal} on the goal, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        goal = create_goal(ctx, space, @test.company, @test.space, @test.goal)

        assert {code, res} = mutation(ctx.conn, [:goals, :update_parent_goal], %{
          goal_id: Paths.goal_id(goal),
          parent_goal_id: nil
        })
        assert code == @test.expected

        case @test.expected do
          200 -> assert res.success == true
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "Goal not found"
        end
      end
    end
  end

  describe "search parent goal" do
    test "it requires authentication", ctx do
      assert {401, _} = query(ctx.conn, [:goals, :search_parent_goal], %{query: ""})
    end

    test "it requires a goal_id and query", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = query(ctx.conn, [:goals, :search_parent_goal], %{})
      assert res.message == "Missing required fields: query, goal_id"
    end

    test "it returns 404 if the goal does not exist", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      goal_id = Ecto.UUID.generate() |> Paths.goal_id()
      assert {404, res} = query(ctx.conn, [:goals, :search_parent_goal], %{goal_id: goal_id, query: ""})
      assert res.message == "Goal not found"
    end

    test "it returns potential parent goals", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      ctx = Factory.add_goal(ctx, :parent_goal1, :marketing)
      ctx = Factory.add_goal(ctx, :parent_goal2, :marketing)

      inputs = %{goal_id: Paths.goal_id(ctx.goal), query: ""}

      assert {200, res} = query(ctx.conn, [:goals, :search_parent_goal], inputs)
      assert length(res.goals) == 2
    end

    test "it filters by search term", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      ctx = Factory.add_goal(ctx, :parent_goal1, :marketing, name: "goal1")
      ctx = Factory.add_goal(ctx, :parent_goal2, :marketing, name: "goal2")

      inputs = %{goal_id: Paths.goal_id(ctx.goal), query: "goal1"}

      assert {200, res} = query(ctx.conn, [:goals, :search_parent_goal], inputs)
      assert length(res.goals) == 1
      assert hd(res.goals).id == Paths.goal_id(ctx.parent_goal1)
    end
  end

  describe "update name" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:goals, :update_name], %{})
    end

    test "it requires a goal_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:goals, :update_name], %{name: "test"})
      assert res.message == "Missing required fields: goal_id"
    end

    test "it requires a name", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:goals, :update_name], %{goal_id: "test"})
      assert res.message == "Missing required fields: name"
    end

    test "it updates the name", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = mutation(ctx.conn, [:goals, :update_name], %{goal_id: Paths.goal_id(ctx.goal), name: "New Name"})
      assert res.success == true

      ctx = Factory.reload(ctx, :goal)
      assert ctx.goal.name == "New Name"
    end
  end

  describe "update name - permissions" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})
      Map.merge(ctx, %{creator: creator})
    end

    tabletest @edit_access_table do
      test "if caller has levels company=#{@test.company}, space=#{@test.space}, goal=#{@test.goal} on the goal, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        goal = create_goal(ctx, space, @test.company, @test.space, @test.goal)

        assert {code, res} = mutation(ctx.conn, [:goals, :update_name], %{
          goal_id: Paths.goal_id(goal),
          name: "Updated Name"
        })
        assert code == @test.expected

        case @test.expected do
          200 -> assert res.success == true
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "Goal not found"
        end
      end
    end
  end

  describe "update description" do
    @content Jason.encode!(RichText.rich_text("Test"))

    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:goals, :update_description], %{})
    end

    test "it requires a goal_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:goals, :update_description], %{description: @content})
      assert res.message == "Missing required fields: goal_id"
    end

    test "it requires a description", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:goals, :update_description], %{goal_id: "test"})
      assert res.message == "Missing required fields: description"
    end

    test "it updates the description", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = mutation(ctx.conn, [:goals, :update_description], %{goal_id: Paths.goal_id(ctx.goal), description: @content})
      assert res.success == true

      ctx = Factory.reload(ctx, :goal)
      assert ctx.goal.description == Jason.decode!(@content)
    end
  end

  describe "update description - permissions" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})
      Map.merge(ctx, %{creator: creator})
    end

    tabletest @edit_access_table do
      test "if caller has levels company=#{@test.company}, space=#{@test.space}, goal=#{@test.goal} on the goal, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        goal = create_goal(ctx, space, @test.company, @test.space, @test.goal)

        assert {code, res} = mutation(ctx.conn, [:goals, :update_description], %{
          goal_id: Paths.goal_id(goal),
          description: Jason.encode!(RichText.rich_text("Test"))
        })
        assert code == @test.expected

        case @test.expected do
          200 -> assert res.success == true
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "Goal not found"
        end
      end
    end
  end

  describe "update due date" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:goals, :update_due_date], %{})
    end

    test "it requires a goal_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:goals, :update_due_date], %{due_date: %{date: "2023-01-01", date_type: "day"}})
      assert res.message == "Missing required fields: goal_id"
    end

    test "it updates the due date", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      contextual_date = %{
        date: "2026-01-01",
        date_type: "day",
        value: "Jan 1, 2026"
      }

      assert {200, res} = mutation(ctx.conn, [:goals, :update_due_date], %{
        goal_id: Paths.goal_id(ctx.goal),
        due_date: contextual_date
      })
      assert res.success == true

      ctx = Factory.reload(ctx, :goal)
      assert Timeframe.end_date(ctx.goal.timeframe) == ~D[2026-01-01]
    end

    test "it can update the due date to nil", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = mutation(ctx.conn, [:goals, :update_due_date], %{goal_id: Paths.goal_id(ctx.goal), due_date: nil})
      assert res.success == true

      ctx = Factory.reload(ctx, :goal)
      assert ctx.goal.timeframe.contextual_end_date == nil
    end
  end

  describe "update due date - permissions" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})
      Map.merge(ctx, %{creator: creator})
    end

    tabletest @edit_access_table do
      test "if caller has levels company=#{@test.company}, space=#{@test.space}, goal=#{@test.goal} on the goal, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        goal = create_goal(ctx, space, @test.company, @test.space, @test.goal)

        contextual_date = %{
          date: "2026-01-01",
          date_type: "day",
          value: "Jan 1, 2026"
        }

        assert {code, res} = mutation(ctx.conn, [:goals, :update_due_date], %{
          goal_id: Paths.goal_id(goal),
          due_date: contextual_date
        })
        assert code == @test.expected

        case @test.expected do
          200 -> assert res.success == true
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "Goal not found"
        end
      end
    end
  end

  describe "update start date" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:goals, :update_start_date], %{})
    end

    test "it requires a goal_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:goals, :update_start_date], %{start_date: %{date: "2023-01-01", date_type: "day"}})
      assert res.message == "Missing required fields: goal_id"
    end

    test "it updates the start date", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      contextual_date = %{
        date: "2025-01-01",
        date_type: "day",
        value: "Jan 1, 2025"
      }

      assert {200, res} = mutation(ctx.conn, [:goals, :update_start_date], %{
        goal_id: Paths.goal_id(ctx.goal),
        start_date: contextual_date
      })
      assert res.success == true

      ctx = Factory.reload(ctx, :goal)
      assert Timeframe.start_date(ctx.goal.timeframe) == ~D[2025-01-01]
    end

    test "it can update the start date to nil", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = mutation(ctx.conn, [:goals, :update_start_date], %{goal_id: Paths.goal_id(ctx.goal), start_date: nil})
      assert res.success == true

      ctx = Factory.reload(ctx, :goal)
      assert ctx.goal.timeframe.contextual_start_date == nil
    end
  end

  describe "update start date - permissions" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})
      Map.merge(ctx, %{creator: creator})
    end

    tabletest @edit_access_table do
      test "if caller has levels company=#{@test.company}, space=#{@test.space}, goal=#{@test.goal} on the goal, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        goal = create_goal(ctx, space, @test.company, @test.space, @test.goal)

        contextual_date = %{
          date: "2025-01-01",
          date_type: "day",
          value: "Jan 1, 2025"
        }

        assert {code, res} = mutation(ctx.conn, [:goals, :update_start_date], %{
          goal_id: Paths.goal_id(goal),
          start_date: contextual_date
        })
        assert code == @test.expected

        case @test.expected do
          200 -> assert res.success == true
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "Goal not found"
        end
      end
    end
  end

  describe "create target" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:goals, :create_target], %{})
    end

    test "it fails if required fields are missing", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:goals, :create_target], %{})
      assert res.message == "Missing required fields: goal_id, name"
    end

    test "it adds a target to the goal", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      inputs = %{
        goal_id: Paths.goal_id(ctx.goal),
        name: "New Target",
        start_value: 0,
        target_value: 100,
        unit: "USD"
      }

      assert {200, res} = mutation(ctx.conn, [:goals, :create_target], inputs)
      assert res.success == true

      target = Repo.get(Operately.Goals.Target, res.target_id)

      assert target.name == inputs.name
      assert target.from == inputs.start_value
      assert target.to == inputs.target_value
      assert target.unit == inputs.unit
      assert target.goal_id == ctx.goal.id
      assert target.value == inputs.start_value
    end

    test "rejects oversized names and units without changes through either API", ctx do
      ctx = ctx |> Factory.add_api_token(:token, :creator, read_only: false) |> Factory.log_in_person(:creator)
      targets_before = Repo.all(from(t in Target, where: t.goal_id == ^ctx.goal.id, order_by: t.id))
      activities_before = Repo.aggregate(Activity, :count)
      inputs = %{goal_id: Paths.goal_id(ctx.goal), name: "Revenue", start_value: 0, target_value: 100, unit: "USD"}

      for value <- [String.duplicate("a", 256), String.duplicate("e\u0301", 128)], fields <- [[:name], [:unit], [:name, :unit]] do
        invalid_inputs = Enum.reduce(fields, inputs, &Map.put(&2, &1, value))
        assert {400, response} = mutation(ctx.conn, [:goals, :create_target], invalid_inputs)
        assert response.message =~ "255"
        assert {400, _} = external_mutation(Phoenix.ConnTest.build_conn(), ctx.token, "goals/create_target", invalid_inputs)
        assert Repo.all(from(t in Target, where: t.goal_id == ^ctx.goal.id, order_by: t.id)) == targets_before
        assert Repo.aggregate(Activity, :count) == activities_before
      end
    end

    test "accepts names and units of 255 Unicode characters", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      value = String.duplicate("😀", 255)
      inputs = %{goal_id: Paths.goal_id(ctx.goal), name: value, start_value: 0, target_value: 100, unit: value}
      assert {200, _} = mutation(ctx.conn, [:goals, :create_target], inputs)
      target = Repo.get_by!(Target, goal_id: ctx.goal.id, name: value)
      assert target.unit == value
    end

    test "rejects blank names and units as validation errors", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      inputs = %{goal_id: Paths.goal_id(ctx.goal), name: "Revenue", start_value: 0, target_value: 100, unit: "USD"}
      targets_before = Repo.all(from(t in Target, where: t.goal_id == ^ctx.goal.id, order_by: t.id))

      for field <- [:name, :unit] do
        assert {400, _} = mutation(ctx.conn, [:goals, :create_target], Map.put(inputs, field, "   "))
        assert Repo.all(from(t in Target, where: t.goal_id == ^ctx.goal.id, order_by: t.id)) == targets_before
      end
    end
  end

  describe "create target - permissions" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})
      Map.merge(ctx, %{creator: creator})
    end

    tabletest @edit_access_table do
      test "if caller has levels company=#{@test.company}, space=#{@test.space}, goal=#{@test.goal} on the goal, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        goal = create_goal(ctx, space, @test.company, @test.space, @test.goal)

        assert {code, res} = mutation(ctx.conn, [:goals, :create_target], %{
          goal_id: Paths.goal_id(goal),
          name: "New Target",
          start_value: 0,
          target_value: 100,
          unit: "USD"
        })
        assert code == @test.expected

        case @test.expected do
          200 -> assert Map.has_key?(res, :target_id)
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "Goal not found"
        end
      end
    end
  end

  describe "delete target" do
    test "it rejects a target from another company without changes", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      other =
        %{}
        |> Factory.setup()
        |> Factory.add_space(:space)
        |> Factory.add_goal(:goal, :space, targets: [])
        |> Factory.add_goal_target(:target, :goal, index: 5)

      assert {:error, :not_found} = Operately.Goals.Goal.get(ctx.creator, id: other.goal.id)

      goal_ids = [ctx.goal.id, other.goal.id]
      targets_query = from(t in Target, where: t.goal_id in ^goal_ids, order_by: t.id)
      targets_before = Repo.all(targets_query)
      activities_before = Repo.aggregate(Activity, :count)

      inputs = %{goal_id: Paths.goal_id(ctx.goal), target_id: Paths.target_id(other.target)}

      assert {404, _} = mutation(ctx.conn, [:goals, :delete_target], inputs)
      assert Repo.all(targets_query) == targets_before
      assert Repo.aggregate(Activity, :count) == activities_before
    end

    setup ctx do
      Factory.add_goal_target(ctx, :target, :goal)
    end

    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:goals, :delete_target], %{})
    end

    test "it fails if required fields are missing", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:goals, :delete_target], %{})
      assert res.message == "Missing required fields: goal_id, target_id"
    end

    test "it deletes the target", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      inputs = %{
        goal_id: Paths.goal_id(ctx.goal),
        target_id: Paths.target_id(ctx.target)
      }

      assert {200, res} = mutation(ctx.conn, [:goals, :delete_target], inputs)
      assert res.success == true

      assert Repo.get(Operately.Goals.Target, ctx.target.id) == nil
    end

    test "it returns 404 if target does not exist", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      inputs = %{
        goal_id: Paths.goal_id(ctx.goal),
        target_id: Ecto.UUID.generate() |> Paths.target_id()
      }

      assert {404, res} = mutation(ctx.conn, [:goals, :delete_target], inputs)
      assert res.message == "Target not found"
    end

    test "it returns 404 if the goal does not exist", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      inputs = %{
        goal_id: Paths.goal_id(Ecto.UUID.generate()),
        target_id: Paths.target_id(ctx.target)
      }

      assert {404, res} = mutation(ctx.conn, [:goals, :delete_target], inputs)
      assert res.message == "Goal not found"
    end
  end

  describe "delete target - permissions" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})
      Map.merge(ctx, %{creator: creator})
    end

    tabletest @edit_access_table do
      test "if caller has levels company=#{@test.company}, space=#{@test.space}, goal=#{@test.goal} on the goal, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        goal = create_goal(ctx, space, @test.company, @test.space, @test.goal)
        target = goal_target_fixture(goal)

        assert {code, res} = mutation(ctx.conn, [:goals, :delete_target], %{
          goal_id: Paths.goal_id(goal),
          target_id: Paths.target_id(target)
        })
        assert code == @test.expected

        case @test.expected do
          200 -> assert res.success == true
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "Goal not found"
        end
      end
    end
  end

  describe "update target value" do
    test "it rejects a target from another company without changes", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      other =
        %{}
        |> Factory.setup()
        |> Factory.add_space(:space)
        |> Factory.add_goal(:goal, :space, targets: [])
        |> Factory.add_goal_target(:target, :goal, index: 5)

      assert {:error, :not_found} = Operately.Goals.Goal.get(ctx.creator, id: other.goal.id)

      goal_ids = [ctx.goal.id, other.goal.id]
      targets_query = from(t in Target, where: t.goal_id in ^goal_ids, order_by: t.id)
      targets_before = Repo.all(targets_query)
      activities_before = Repo.aggregate(Activity, :count)

      inputs = %{goal_id: Paths.goal_id(ctx.goal), target_id: Paths.target_id(other.target), value: 42}

      assert {404, _} = mutation(ctx.conn, [:goals, :update_target_value], inputs)
      assert Repo.all(targets_query) == targets_before
      assert Repo.aggregate(Activity, :count) == activities_before
    end

    setup ctx do
      Factory.add_goal_target(ctx, :target, :goal)
    end

    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:goals, :update_target_value], %{})
    end

    test "it fails if required fields are missing", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:goals, :update_target_value], %{})
      assert res.message == "Missing required fields: goal_id, target_id, value"
    end

    test "it returns 404 if target does not exist", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      inputs = %{
        goal_id: Paths.goal_id(ctx.goal),
        target_id: Ecto.UUID.generate() |> Paths.target_id(),
        value: 42
      }

      assert {404, res} = mutation(ctx.conn, [:goals, :update_target_value], inputs)
      assert res.message == "Target not found"
    end

    test "it returns 404 if the goal does not exist", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      inputs = %{
        goal_id: Paths.goal_id(Ecto.UUID.generate()),
        target_id: Paths.target_id(ctx.target),
        value: 42
      }

      assert {404, res} = mutation(ctx.conn, [:goals, :update_target_value], inputs)
      assert res.message == "Goal not found"
    end

    test "it updates the target value", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      inputs = %{
        goal_id: Paths.goal_id(ctx.goal),
        target_id: Paths.target_id(ctx.target),
        value: 55
      }

      assert {200, res} = mutation(ctx.conn, [:goals, :update_target_value], inputs)
      assert res.success == true

      target = Repo.get(Operately.Goals.Target, ctx.target.id)
      assert target.value == 55
    end
  end

  describe "update target value - permissions" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})
      Map.merge(ctx, %{creator: creator})
    end

    tabletest @edit_access_table do
      test "if caller has levels company=#{@test.company}, space=#{@test.space}, goal=#{@test.goal} on the goal, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        goal = create_goal(ctx, space, @test.company, @test.space, @test.goal)
        target = goal_target_fixture(goal)

        assert {code, res} = mutation(ctx.conn, [:goals, :update_target_value], %{
          goal_id: Paths.goal_id(goal),
          target_id: Paths.target_id(target),
          value: 42
        })
        assert code == @test.expected

        case @test.expected do
          200 -> assert res.success == true
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "Goal not found"
        end
      end
    end
  end

  describe "update target" do
    test "it rejects a target from another company without changes", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      other =
        %{}
        |> Factory.setup()
        |> Factory.add_space(:space)
        |> Factory.add_goal(:goal, :space, targets: [])
        |> Factory.add_goal_target(:target, :goal, index: 5)

      assert {:error, :not_found} = Operately.Goals.Goal.get(ctx.creator, id: other.goal.id)

      goal_ids = [ctx.goal.id, other.goal.id]
      targets_query = from(t in Target, where: t.goal_id in ^goal_ids, order_by: t.id)
      targets_before = Repo.all(targets_query)
      activities_before = Repo.aggregate(Activity, :count)

      inputs = %{goal_id: Paths.goal_id(ctx.goal), target_id: Paths.target_id(other.target), name: "Updated target", start_value: 10, target_value: 200, unit: "EUR"}

      assert {404, _} = mutation(ctx.conn, [:goals, :update_target], inputs)
      assert Repo.all(targets_query) == targets_before
      assert Repo.aggregate(Activity, :count) == activities_before
    end

    setup ctx do
      Factory.add_goal_target(ctx, :target, :goal)
    end

    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:goals, :update_target], %{})
    end

    test "it fails if required fields are missing", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:goals, :update_target], %{})
      assert res.message == "Missing required fields: goal_id, target_id"
    end

    test "it returns 404 if target does not exist", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      inputs = %{
        goal_id: Paths.goal_id(ctx.goal),
        target_id: Ecto.UUID.generate() |> Paths.target_id(),
        name: "Updated Target",
        start_value: 10,
        target_value: 200,
        unit: "EUR"
      }

      assert {404, res} = mutation(ctx.conn, [:goals, :update_target], inputs)
      assert res.message == "Target not found"
    end

    test "it returns 404 if the goal does not exist", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      inputs = %{
        goal_id: Paths.goal_id(Ecto.UUID.generate()),
        target_id: Paths.target_id(ctx.target),
        name: "Updated Target",
        start_value: 10,
        target_value: 200,
        unit: "EUR"
      }

      assert {404, res} = mutation(ctx.conn, [:goals, :update_target], inputs)
      assert res.message == "Goal not found"
    end

    test "it updates the target", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      inputs = %{
        goal_id: Paths.goal_id(ctx.goal),
        target_id: Paths.target_id(ctx.target),
        name: "Updated Target",
        start_value: 10,
        target_value: 200,
        unit: "EUR"
      }

      assert {200, res} = mutation(ctx.conn, [:goals, :update_target], inputs)
      assert res.success == true

      target = Repo.get(Operately.Goals.Target, ctx.target.id)
      assert target.name == "Updated Target"
      assert target.from == 10
      assert target.to == 200
      assert target.unit == "EUR"
    end

    test "it does not update the target when all attributes are nil", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      original_target = Repo.get(Operately.Goals.Target, ctx.target.id)

      inputs = %{
        goal_id: Paths.goal_id(ctx.goal),
        target_id: Paths.target_id(ctx.target)
      }

      assert {200, res} = mutation(ctx.conn, [:goals, :update_target], inputs)
      assert res.success == true

      target = Repo.get(Operately.Goals.Target, ctx.target.id)
      assert target.name == original_target.name
      assert target.from == original_target.from
      assert target.to == original_target.to
      assert target.unit == original_target.unit
      assert target.updated_at == original_target.updated_at
    end

    test "rejects oversized names and units without changes through either API", ctx do
      ctx = ctx |> Factory.add_api_token(:token, :creator, read_only: false) |> Factory.log_in_person(:creator)
      targets_before = Repo.all(from(t in Target, where: t.goal_id == ^ctx.goal.id, order_by: t.id))
      activities_before = Repo.aggregate(Activity, :count)
      inputs = %{target_id: Paths.target_id(ctx.target), goal_id: Paths.goal_id(ctx.goal), name: "Revenue", start_value: 0, target_value: 100, unit: "USD"}

      for value <- [String.duplicate("a", 256), String.duplicate("e\u0301", 128)], fields <- [[:name], [:unit], [:name, :unit]] do
        invalid_inputs = Enum.reduce(fields, inputs, &Map.put(&2, &1, value))
        assert {400, response} = mutation(ctx.conn, [:goals, :update_target], invalid_inputs)
        assert response.message =~ "255"
        assert {400, _} = external_mutation(Phoenix.ConnTest.build_conn(), ctx.token, "goals/update_target", invalid_inputs)
        assert Repo.all(from(t in Target, where: t.goal_id == ^ctx.goal.id, order_by: t.id)) == targets_before
        assert Repo.aggregate(Activity, :count) == activities_before
      end
    end

    test "accepts names and units of 255 Unicode characters", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      value = String.duplicate("😀", 255)
      inputs = %{target_id: Paths.target_id(ctx.target), goal_id: Paths.goal_id(ctx.goal), name: value, start_value: 0, target_value: 100, unit: value}
      assert {200, _} = mutation(ctx.conn, [:goals, :update_target], inputs)
      target = Repo.get_by!(Target, goal_id: ctx.goal.id, name: value)
      assert target.unit == value
    end

    test "rejects blank names and units as validation errors", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      inputs = %{target_id: Paths.target_id(ctx.target), goal_id: Paths.goal_id(ctx.goal), name: "Revenue", start_value: 0, target_value: 100, unit: "USD"}
      targets_before = Repo.all(from(t in Target, where: t.goal_id == ^ctx.goal.id, order_by: t.id))

      for field <- [:name, :unit] do
        assert {400, _} = mutation(ctx.conn, [:goals, :update_target], Map.put(inputs, field, "   "))
        assert Repo.all(from(t in Target, where: t.goal_id == ^ctx.goal.id, order_by: t.id)) == targets_before
      end
    end
  end

  describe "update target - permissions" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})
      Map.merge(ctx, %{creator: creator})
    end

    tabletest @edit_access_table do
      test "if caller has levels company=#{@test.company}, space=#{@test.space}, goal=#{@test.goal} on the goal, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        goal = create_goal(ctx, space, @test.company, @test.space, @test.goal)
        target = goal_target_fixture(goal)

        assert {code, res} = mutation(ctx.conn, [:goals, :update_target], %{
          goal_id: Paths.goal_id(goal),
          target_id: Paths.target_id(target),
          name: "Updated Target",
          start_value: 10,
          target_value: 200,
          unit: "EUR"
        })
        assert code == @test.expected

        case @test.expected do
          200 -> assert res.success == true
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "Goal not found"
        end
      end
    end
  end

  describe "update target index" do
    test "it rejects a target from another company without changes", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      other =
        %{}
        |> Factory.setup()
        |> Factory.add_space(:space)
        |> Factory.add_goal(:goal, :space, targets: [])
        |> Factory.add_goal_target(:target, :goal, index: 5)

      assert {:error, :not_found} = Operately.Goals.Goal.get(ctx.creator, id: other.goal.id)

      goal_ids = [ctx.goal.id, other.goal.id]
      targets_query = from(t in Target, where: t.goal_id in ^goal_ids, order_by: t.id)
      targets_before = Repo.all(targets_query)
      activities_before = Repo.aggregate(Activity, :count)

      inputs = %{goal_id: Paths.goal_id(ctx.goal), target_id: Paths.target_id(other.target), index: 0}

      assert {404, _} = mutation(ctx.conn, [:goals, :update_target_index], inputs)
      assert Repo.all(targets_query) == targets_before
      assert Repo.aggregate(Activity, :count) == activities_before
    end

    setup ctx do
      targets = Operately.Repo.preload(ctx.goal, :targets).targets |> Enum.sort_by(& &1.index)

      ctx
      |> Map.put(:target1, Enum.at(targets, 0))
      |> Map.put(:target2, Enum.at(targets, 1))
    end

    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:goals, :update_target_index], %{})
    end

    test "it fails if required fields are missing", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:goals, :update_target_index], %{})
      assert res.message == "Missing required fields: goal_id, target_id, index"
    end

    test "it returns 404 if target does not exist", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      inputs = %{
        goal_id: Paths.goal_id(ctx.goal),
        target_id: Ecto.UUID.generate() |> Paths.target_id(),
        index: 1
      }

      assert {404, res} = mutation(ctx.conn, [:goals, :update_target_index], inputs)
      assert res.message == "Target not found"
    end

    test "it returns 404 if the goal does not exist", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      inputs = %{
        goal_id: Paths.goal_id(Ecto.UUID.generate()),
        target_id: Paths.target_id(ctx.target1),
        index: 1
      }

      assert {404, res} = mutation(ctx.conn, [:goals, :update_target_index], inputs)
      assert res.message == "Goal not found"
    end

    test "it updates the target index", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      ctx = Factory.add_goal_target(ctx, :target3, :goal)
      ctx = Factory.reload(ctx, :goal)

      inputs = %{goal_id: Paths.goal_id(ctx.goal), target_id: Paths.target_id(ctx.target3)}

      # moving target3 to the first position
      assert {200, res} = mutation(ctx.conn, [:goals, :update_target_index], Map.put(inputs, :index, 0))
      assert res.success == true
      assert target_order(ctx.goal.id) == [ctx.target3.id, ctx.target1.id, ctx.target2.id]

      # moving target3 to the second position
      assert {200, res} = mutation(ctx.conn, [:goals, :update_target_index], Map.put(inputs, :index, 1))
      assert res.success == true
      assert target_order(ctx.goal.id) == [ctx.target1.id, ctx.target3.id, ctx.target2.id]

      # moving target3 to the last position
      assert {200, res} = mutation(ctx.conn, [:goals, :update_target_index], Map.put(inputs, :index, 2))
      assert res.success == true
      assert target_order(ctx.goal.id) == [ctx.target1.id, ctx.target2.id, ctx.target3.id]
    end

    defp target_order(goal_id) do
      from(t in Operately.Goals.Target, where: t.goal_id == ^goal_id)
      |> Operately.Repo.all()
      |> Enum.sort_by(& &1.index)
      |> Enum.map(& &1.id)
    end
  end

  describe "update target index - permissions" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})
      Map.merge(ctx, %{creator: creator})
    end

    tabletest @edit_access_table do
      test "if caller has levels company=#{@test.company}, space=#{@test.space}, goal=#{@test.goal} on the goal, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        goal = create_goal(ctx, space, @test.company, @test.space, @test.goal)
        target = goal_target_fixture(goal)

        assert {code, res} = mutation(ctx.conn, [:goals, :update_target_index], %{
          goal_id: Paths.goal_id(goal),
          target_id: Paths.target_id(target),
          index: 0
        })
        assert code == @test.expected

        case @test.expected do
          200 -> assert res.success == true
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "Goal not found"
        end
      end
    end
  end

  describe "update champion" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:goals, :update_champion], %{})
    end

    test "it requires a goal_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:goals, :update_champion], %{champion_id: "test"})
      assert res.message == "Missing required fields: goal_id"
    end

    test "it updates the champion", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      ctx = Factory.add_company_member(ctx, :new_champion)

      inputs = %{
        goal_id: Paths.goal_id(ctx.goal),
        champion_id: Paths.person_id(ctx.new_champion)
      }

      assert {200, res} = mutation(ctx.conn, [:goals, :update_champion], inputs)
      assert res.success == true

      ctx = Factory.reload(ctx, :goal)
      assert ctx.goal.champion_id == ctx.new_champion.id
    end

    test "it can remove the champion", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      inputs = %{
        goal_id: Paths.goal_id(ctx.goal),
        champion_id: nil
      }

      assert {200, res} = mutation(ctx.conn, [:goals, :update_champion], inputs)
      assert res.success == true

      ctx = Factory.reload(ctx, :goal)
      assert ctx.goal.champion_id == nil
    end
  end

  describe "update champion - permissions" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})
      Map.merge(ctx, %{creator: creator})
    end

    tabletest @full_access_table do
      test "if caller has levels company=#{@test.company}, space=#{@test.space}, goal=#{@test.goal} on the goal, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        goal = create_goal(ctx, space, @test.company, @test.space, @test.goal)

        assert {code, res} = mutation(ctx.conn, [:goals, :update_champion], %{
          goal_id: Paths.goal_id(goal),
          champion_id: nil
        })
        assert code == @test.expected

        case @test.expected do
          200 -> assert res.success == true
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "Goal not found"
        end
      end
    end
  end

  describe "update_reviewer" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:goals, :update_reviewer], %{})
    end

    test "it requires a goal_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:goals, :update_reviewer], %{reviewer_id: "test"})
      assert res.message == "Missing required fields: goal_id"
    end

    test "it updates the reviewer", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      ctx = Factory.add_company_member(ctx, :new_reviewer)

      inputs = %{
        goal_id: Paths.goal_id(ctx.goal),
        reviewer_id: Paths.person_id(ctx.new_reviewer)
      }

      assert {200, res} = mutation(ctx.conn, [:goals, :update_reviewer], inputs)
      assert res.success == true

      ctx = Factory.reload(ctx, :goal)
      assert ctx.goal.reviewer_id == ctx.new_reviewer.id
    end

    test "it can remove the reviewer", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      inputs = %{
        goal_id: Paths.goal_id(ctx.goal),
        reviewer_id: nil
      }

      assert {200, res} = mutation(ctx.conn, [:goals, :update_reviewer], inputs)
      assert res.success == true

      ctx = Factory.reload(ctx, :goal)
      assert ctx.goal.reviewer_id == nil
    end
  end

  describe "update reviewer - permissions" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})
      Map.merge(ctx, %{creator: creator})
    end

    tabletest @full_access_table do
      test "if caller has levels company=#{@test.company}, space=#{@test.space}, goal=#{@test.goal} on the goal, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        goal = create_goal(ctx, space, @test.company, @test.space, @test.goal)

        assert {code, res} = mutation(ctx.conn, [:goals, :update_reviewer], %{
          goal_id: Paths.goal_id(goal),
          reviewer_id: nil
        })
        assert code == @test.expected

        case @test.expected do
          200 -> assert res.success == true
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "Goal not found"
        end
      end
    end
  end

  defp assert_includes_person(people, person_id, access_level) do
    person = Operately.People.get_person!(person_id)
    returned_person = Enum.find(people, fn p -> p.id == Paths.person_id(person) end)

    assert returned_person != nil
    assert returned_person.access_level == Binding.from_atom(access_level)
  end

  defp start_waiting_access_change(conn, goal_id) do
    parent = self()

    task =
      Task.async(fn ->
        Sandbox.unboxed_run(Repo, fn ->
          [[pid]] = Repo.query!("SELECT pg_backend_pid()").rows
          send(parent, {:access_change_started, pid})
          levels = %{company: Binding.edit_access(), space: Binding.full_access()}
          mutation(conn, [:goals, :update_access_levels], %{goal_id: goal_id, access_levels: levels})
        end)
      end)

    assert_receive {:access_change_started, pid}, 5_000
    assert_waiting_on_move(pid, 200)
    task
  end

  defp assert_waiting_on_move(pid, attempts) do
    [[blocked]] = Repo.query!("SELECT pg_backend_pid() = ANY(pg_blocking_pids($1))", [pid]).rows

    unless blocked do
      assert attempts > 0, "the access change did not wait for the goal move"
      Process.sleep(10)
      assert_waiting_on_move(pid, attempts - 1)
    end
  end

  defp goal_binding(goal, group_attrs) do
    context = Access.get_context!(goal_id: goal.id)
    group = Access.get_group!(Keyword.put_new(group_attrs, :tag, :standard))
    Access.get_binding(context_id: context.id, group_id: group.id)
  end

  defp direct_binding(goal, person) do
    context = Access.get_context!(goal_id: goal.id)
    group = Access.get_group!(person_id: person.id)

    Access.get_binding(context_id: context.id, group_id: group.id)
  end

  defp assert_binding_access(goal, person, access_level) do
    binding = direct_binding(goal, person)

    assert binding
    assert binding.access_level == access_level
  end

  #
  # Helpers for permissions tests
  #

  def create_space(ctx) do
    group_fixture(ctx.creator, %{company_id: ctx.company.id, company_permissions: Binding.no_access()})
  end

  def create_goal(ctx, space, company_members_level, space_members_level, goal_member_level) do
    goal_attrs = %{
      space_id: space.id,
      company_access_level: Binding.from_atom(company_members_level),
      space_access_level: Binding.from_atom(space_members_level),
    }

    goal = goal_fixture(ctx.creator, goal_attrs)

    if goal_member_level != :no_access do
      context = Access.get_context!(goal_id: goal.id)
      {:ok, _} = Access.bind_person(context, ctx.person.id, Binding.from_atom(goal_member_level))
    end

    if space_members_level != :no_access do
      {:ok, _} = Operately.Groups.add_members(ctx.creator, space.id, [%{
        id: ctx.person.id,
        access_level: Binding.from_atom(space_members_level)
      }])
    end

    Operately.Repo.preload(goal, :access_context)
  end
end
