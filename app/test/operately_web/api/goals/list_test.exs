defmodule OperatelyWeb.Api.Goals.ListTest do
  use OperatelyWeb.TurboCase

  import Operately.GroupsFixtures
  import Operately.PeopleFixtures
  import Operately.GoalsFixtures

  alias OperatelyWeb.Paths
  alias Operately.Access.Binding
  alias Operately.{Repo, Groups}
  alias Operately.Support.RichText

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

  describe "project inclusion" do
    setup ctx do
      ctx =
        ctx
        |> Factory.setup()
        |> Factory.add_company_member(:requester)
        |> Factory.add_company_member(:project_champion)
        |> Factory.add_company_member(:project_reviewer)
        |> Factory.add_space(:space)
        |> Factory.add_goal(:goal, :space)
        |> Factory.add_project(:visible_project, :space, goal: :goal, company_access_level: Binding.view_access())
        |> Factory.add_project(:private_project, :space,
          goal: :goal,
          name: "Private linked project",
          champion: :project_champion,
          reviewer: :project_reviewer,
          company_access_level: Binding.no_access(),
          space_access_level: Binding.no_access()
        )

      {:ok, private_project} = Operately.Projects.update_project(ctx.private_project, %{description: RichText.rich_text("Private project description")})

      ctx
      |> Map.put(:private_project, private_project)
      |> Factory.log_in_person(:requester)
    end

    test "includes only projects the requester can view and restores a project after access is granted", ctx do
      inputs = %{
        space_id: Paths.space_id(ctx.space),
        include_projects: true,
        include_space: true,
        include_champion: true,
        include_reviewer: true
      }

      assert {200, response} = query(ctx.conn, [:goals, :list], inputs)
      assert [goal] = response.goals
      assert goal.id == Paths.goal_id(ctx.goal)
      assert goal.space.id == Paths.space_id(ctx.space)
      assert goal.champion.id == Paths.person_id(ctx.creator)
      assert goal.reviewer.id == Paths.person_id(ctx.creator)
      assert Enum.map(goal.projects, & &1.id) == [Paths.project_id(ctx.visible_project)]

      serialized = Jason.encode!(response)
      refute serialized =~ Paths.project_id(ctx.private_project)
      refute serialized =~ ctx.private_project.name
      refute serialized =~ "Private project description"
      refute serialized =~ ctx.project_champion.full_name
      refute serialized =~ ctx.project_reviewer.full_name

      Factory.add_project_contributor(ctx, :requester_contributor, :private_project, requester_contributor: ctx.requester)

      assert {200, response} = query(ctx.conn, [:goals, :list], inputs)
      assert [goal] = response.goals
      assert MapSet.new(Enum.map(goal.projects, & &1.id)) == MapSet.new([Paths.project_id(ctx.visible_project), Paths.project_id(ctx.private_project)])

      private_project = Enum.find(goal.projects, &(&1.id == Paths.project_id(ctx.private_project)))
      assert private_project.description =~ "Private project description"
      assert private_project.champion.id == Paths.person_id(ctx.project_champion)
      assert private_project.reviewer.id == Paths.person_id(ctx.project_reviewer)
    end

    test "returns an empty project list when every linked project is private and leaves projects unloaded without the include", ctx do
      ctx =
        ctx
        |> Factory.add_goal(:private_only_goal, :space)
        |> Factory.add_project(:another_private_project, :space,
          goal: :private_only_goal,
          company_access_level: Binding.no_access(),
          space_access_level: Binding.no_access()
        )

      assert {200, response} = query(ctx.conn, [:goals, :list], %{include_projects: true})
      assert goal = Enum.find(response.goals, &(&1.id == Paths.goal_id(ctx.private_only_goal)))
      assert goal.projects == []

      for inputs <- [%{}, %{include_projects: false}] do
        assert {200, response} = query(ctx.conn, [:goals, :list], inputs)
        assert goal = Enum.find(response.goals, &(&1.id == Paths.goal_id(ctx.goal)))
        assert goal.projects == nil
      end
    end

    test "keeps company and optional space filtering", ctx do
      ctx =
        ctx
        |> Factory.add_space(:another_space)
        |> Factory.add_goal(:another_goal, :another_space)
        |> Factory.add_account(:other_account)

      ctx = Factory.add_company(ctx, :other_company, ctx.other_account)

      other_creator = Ecto.assoc(ctx.other_company, :people) |> Repo.one!()
      other_space = group_fixture(other_creator, %{company_id: ctx.other_company.id})
      goal_fixture(other_creator, %{space_id: other_space.id})

      for inputs <- [%{}, %{space_id: nil}] do
        assert {200, response} = query(ctx.conn, [:goals, :list], inputs)
        ids = MapSet.new(Enum.map(response.goals, & &1.id))
        assert ids == MapSet.new([Paths.goal_id(ctx.goal), Paths.goal_id(ctx.another_goal)])
      end

      assert {200, response} = query(ctx.conn, [:goals, :list], %{space_id: Paths.space_id(ctx.space)})
      assert Enum.map(response.goals, & &1.id) == [Paths.goal_id(ctx.goal)]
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
