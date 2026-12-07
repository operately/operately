defmodule OperatelyWeb.Api.Goals.ListTest do
  use OperatelyWeb.TurboCase

  import Operately.GroupsFixtures
  import Operately.PeopleFixtures
  import Operately.GoalsFixtures

  alias OperatelyWeb.Paths
  alias Operately.Access.Binding
  alias Operately.{Repo, Groups}

  describe "related resource access" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.add_company_member(:viewer)
      |> Factory.add_space(:space, company_permissions: Binding.no_access())
      |> Factory.add_goal(:parent, :space, name: "Private parent marker", company_access: Binding.no_access(), space_access: Binding.no_access())
      |> Factory.add_goal(:child, :space, parent_goal: :parent, company_access: Binding.no_access(), space_access: Binding.no_access())
      |> Factory.add_api_token(:token, :viewer)
      |> Factory.log_in_person(:viewer)
      |> tap(fn fixture ->
        context = Operately.Access.get_context!(goal_id: fixture.child.id)
        {:ok, _} = Operately.Access.bind_person(context, fixture.viewer.id, Binding.view_access())
      end)
    end

    test "keeps a visible child without disclosing its private parent", ctx do
      assert {404, _} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(ctx.parent)})
      assert {200, %{goal: direct_child}} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(ctx.child)})
      assert direct_child.parent_goal == nil
      assert direct_child.parent_goal_id == nil

      for inputs <- [%{}, %{space_id: Paths.space_id(ctx.space)}] do
        for response <- [query(ctx.conn, [:goals, :list], inputs), external_query(ctx.conn, ctx.token, "goals/list", inputs)] do
          assert {200, %{goals: goals}} = response
          assert child = Enum.find(goals, &(&1.id == Paths.goal_id(ctx.child)))
          assert child.parent_goal == nil
          assert child.parent_goal_id == nil
          refute inspect(goals) =~ "Private parent marker"
          refute inspect(goals) =~ Paths.goal_id(ctx.parent)
        end
      end

      context = Operately.Access.get_context!(goal_id: ctx.parent.id)
      {:ok, _} = Operately.Access.bind_person(context, ctx.viewer.id, Binding.view_access())

      for response <- [query(ctx.conn, [:goals, :list], %{}), external_query(ctx.conn, ctx.token, "goals/list", %{})] do
        assert {200, %{goals: goals}} = response
        assert child = Enum.find(goals, &(&1.id == Paths.goal_id(ctx.child)))
        assert child.parent_goal_id == Paths.goal_id(ctx.parent)
        assert child.parent_goal.name == "Private parent marker"
      end
    end

    test "omits inaccessible requested projects and space while retaining the goal", ctx do
      ctx =
        ctx
        |> Factory.add_project(:private_project, :space,
          goal: :child,
          company_access_level: Binding.no_access(),
          space_access_level: Binding.no_access()
        )

      inputs = %{include_projects: true, include_space: true}
      assert {200, %{goals: goals}} = query(ctx.conn, [:goals, :list], inputs)
      assert child = Enum.find(goals, &(&1.id == Paths.goal_id(ctx.child)))
      assert child.projects == []
      assert child.space == nil

      space_context = Operately.Access.get_context!(group_id: ctx.space.id)
      project_context = Operately.Access.get_context!(project_id: ctx.private_project.id)
      {:ok, _} = Operately.Access.bind_person(space_context, ctx.viewer.id, Binding.view_access())
      {:ok, _} = Operately.Access.bind_person(project_context, ctx.viewer.id, Binding.view_access())

      assert {200, %{goals: goals}} = query(ctx.conn, [:goals, :list], inputs)
      assert child = Enum.find(goals, &(&1.id == Paths.goal_id(ctx.child)))
      assert child.space.id == Paths.space_id(ctx.space)
      assert Enum.map(child.projects, & &1.id) == [Paths.project_id(ctx.private_project)]
    end
  end

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = query(ctx.conn, [:goals, :list], %{})
    end
  end

  describe "permissions" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})
      space = group_fixture(creator, %{company_id: ctx.company.id})
      space_id = Paths.space_id(space)

      Map.merge(ctx, %{space: space, space_id: space_id, creator: creator})
    end

    test "company members have no access", ctx do
      Enum.each(1..3, fn _ ->
        goal_fixture(ctx.creator, %{
          space_id: ctx.space.id,
          company_access_level: Binding.no_access(),
        })
      end)

      assert {200, res} = query(ctx.conn, [:goals, :list], %{space_id: ctx.space_id})
      assert length(res.goals) == 0

      goal_fixture(ctx.creator, %{
        space_id: ctx.space.id,
        company_access_level: Binding.view_access(),
      })

      assert {200, res} = query(ctx.conn, [:goals, :list], %{space_id: ctx.space_id})
      assert length(res.goals) == 1
    end

    test "company members have access", ctx do
      goal_fixture(ctx.creator, %{
        space_id: ctx.space.id,
        company_access_level: Binding.no_access(),
      })
      goals = Enum.map(1..3, fn _ ->
        goal_fixture(ctx.creator, %{
          space_id: ctx.space.id,
          company_access_level: Binding.view_access(),
        })
      end)

      assert {200, res} = query(ctx.conn, [:goals, :list], %{space_id: ctx.space_id})

      assert_goals(res, goals)
    end

    test "space members have no access", ctx do
      add_person_to_space(ctx)

      Enum.each(1..3, fn _ ->
        goal_fixture(ctx.creator, %{
          space_id: ctx.space.id,
          company_access_level: Binding.no_access(),
          space_access_level: Binding.no_access(),
        })
      end)

      assert {200, res} = query(ctx.conn, [:goals, :list], %{space_id: ctx.space_id})
      assert length(res.goals) == 0

      goal_fixture(ctx.creator, %{
        space_id: ctx.space.id,
        company_access_level: Binding.no_access(),
        space_access_level: Binding.view_access(),
      })

      assert {200, res} = query(ctx.conn, [:goals, :list], %{space_id: ctx.space_id})
      assert length(res.goals) == 1
    end

    test "space members have access", ctx do
      add_person_to_space(ctx)

      goals = Enum.map(1..3, fn _ ->
        goal_fixture(ctx.creator, %{
          space_id: ctx.space.id,
          company_access_level: Binding.no_access(),
          space_access_level: Binding.view_access(),
        })
      end)

      assert {200, res} = query(ctx.conn, [:goals, :list], %{space_id: ctx.space_id})

      assert_goals(res, goals)
    end

    test "champions have access", ctx do
      champion = person_fixture_with_account(%{company_id: ctx.company.id})
      goal = goal_fixture(ctx.creator, %{
        space_id: ctx.space.id,
        champion_id: champion.id,
        company_access_level: Binding.no_access(),
        space_access_level: Binding.no_access(),
      })

      account = Repo.preload(champion, :account).account
      conn = log_in_account(ctx.conn, account)

      assert {200, res} = query(conn, [:goals, :list], %{space_id: ctx.space_id})

      assert_goals(res, [goal])
    end

    test "reviewers have access", ctx do
      reviewer = person_fixture_with_account(%{company_id: ctx.company.id})
      goal = goal_fixture(ctx.creator, %{
        space_id: ctx.space.id,
        reviewer_id: reviewer.id,
        company_access_level: Binding.no_access(),
        space_access_level: Binding.no_access(),
      })

      account = Repo.preload(reviewer, :account).account
      conn = log_in_account(ctx.conn, account)

      assert {200, res} = query(conn, [:goals, :list], %{space_id: ctx.space_id})

      assert_goals(res, [goal])
    end
  end

  describe "goals/list functionality" do
    setup :register_and_log_in_account

    test "include_last_check_in", ctx do
      goal1 = goal_fixture(ctx.person, company_id: ctx.company.id, space_id: ctx.company.company_space_id)
      goal2 = goal_fixture(ctx.person, company_id: ctx.company.id, space_id: ctx.company.company_space_id)

      update1 = create_update(ctx.person, goal1)
      update3 = create_update(ctx.person, goal2)

      goal1 = Operately.Goals.Goal.changeset(goal1, %{last_check_in_id: update1.id}) |> Repo.update!()
      goal2 = Operately.Goals.Goal.changeset(goal2, %{last_check_in_id: update3.id}) |> Repo.update!()

      update1 = Operately.Repo.preload(update1, [:author, [reactions: :author]])
      update3 = Operately.Repo.preload(update3, [:author, [reactions: :author]])

      assert {200, res} = query(ctx.conn, [:goals, :list], %{include_last_check_in: true})
      assert length(res.goals) == 2

      assert goal1_response = Enum.find(res.goals, &(&1.id == Paths.goal_id(goal1)))
      assert goal2_response = Enum.find(res.goals, &(&1.id == Paths.goal_id(goal2)))

      assert goal1_response.last_check_in.id == Paths.goal_update_id(update1)
      assert goal2_response.last_check_in.id == Paths.goal_update_id(update3)
    end
  end

  #
  # Helpers
  #

  defp assert_goals(res, goals) do
    assert length(res.goals) == length(goals)

    Enum.each(goals, fn goal ->
      assert Enum.find(res.goals, &(&1.id == Paths.goal_id(goal)))
    end)
  end

  defp add_person_to_space(ctx) do
    Groups.add_members(ctx.person, ctx.space.id, [%{
      id: ctx.person.id,
      access_level: Binding.edit_access(),
    }])
  end

  defp create_update(person, goal) do
    goal_update_fixture(person, goal)
  end
end
