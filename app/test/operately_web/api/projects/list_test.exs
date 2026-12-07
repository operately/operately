defmodule OperatelyWeb.Api.Projects.ListTest do
  use OperatelyWeb.TurboCase

  import Operately.PeopleFixtures
  import Operately.ProjectsFixtures
  import Operately.GoalsFixtures
  import Operately.GroupsFixtures
  import OperatelyWeb.Api.Serializer

  alias Operately.Repo
  alias Operately.Access
  alias Operately.Access.Binding
  alias Operately.Support.Factory

  describe "included privacy" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.add_company_member(:member)
      |> Factory.add_space(:small_space, name: "Small Space")
      |> Factory.add_space(:large_space, name: "Large Space")
      |> Factory.log_in_person(:member)
    end

    test "privacy adds a bounded number of queries as the project list grows", ctx do
      ctx = Factory.add_project(ctx, :public, :small_space, name: "01 Public", company_access_level: Binding.no_access(), space_access_level: Binding.no_access())
      context = Access.get_context!(project_id: ctx.public.id)
      anonymous_group = Access.get_group!(company_id: ctx.company.id, tag: :anonymous)
      Binding.changeset(%{context_id: context.id, group_id: anonymous_group.id, access_level: Binding.view_access()}) |> Repo.insert!()
      ctx = Factory.add_project_contributor(ctx, :public_contributor, :public, public_contributor: ctx.member)

      small_inputs = %{space_id: Paths.space_id(ctx.small_space)}
      {small_disabled, small_disabled_queries} = measured_privacy_list(ctx.conn, Map.put(small_inputs, :include_privacy, false))
      {small_enabled, small_enabled_queries} = measured_privacy_list(ctx.conn, Map.put(small_inputs, :include_privacy, true))

      ctx =
        ctx
        |> Factory.add_project(:internal, :large_space, name: "02 Internal", company_access_level: Binding.view_access(), space_access_level: Binding.no_access())
        |> Factory.add_project(:confidential, :large_space, name: "03 Confidential", company_access_level: Binding.no_access(), space_access_level: Binding.view_access())
        |> Factory.add_project(:secret, :large_space, name: "04 Secret", company_access_level: Binding.no_access(), space_access_level: Binding.no_access(), visibility: "private")

      ctx =
        ctx
        |> Factory.add_project_contributor(:confidential_contributor, :confidential, confidential_contributor: ctx.member)
        |> Factory.add_project_contributor(:secret_contributor, :secret, secret_contributor: ctx.member)

      ctx =
        Enum.reduce(5..20, ctx, fn number, acc ->
          Factory.add_project(acc, :"project#{number}", :large_space, name: "#{number} Internal", company_access_level: Binding.view_access())
        end)

      {large_disabled, large_disabled_queries} = measured_privacy_list(ctx.conn, %{include_privacy: false})
      {large_enabled, large_enabled_queries} = measured_privacy_list(ctx.conn, %{include_privacy: true})
      {omitted, omitted_queries} = measured_privacy_list(ctx.conn, %{})

      assert Enum.map(small_enabled.projects, & &1.id) == Enum.map(small_disabled.projects, & &1.id)
      assert Enum.map(large_enabled.projects, & &1.id) == Enum.map(large_disabled.projects, & &1.id)
      assert Enum.map(large_disabled.projects, & &1.id) == Enum.map(omitted.projects, & &1.id)
      assert Enum.map(large_enabled.projects, & &1.name) == Enum.sort(Enum.map(large_enabled.projects, & &1.name))
      assert length(small_enabled.projects) == 1
      assert length(large_enabled.projects) == 20
      assert Enum.all?(small_disabled.projects ++ large_disabled.projects ++ omitted.projects, &is_nil(&1.privacy))

      expected_privacy = %{
        Paths.project_id(ctx.public) => "public",
        Paths.project_id(ctx.internal) => "internal",
        Paths.project_id(ctx.confidential) => "confidential",
        Paths.project_id(ctx.secret) => "secret"
      }

      for project <- large_enabled.projects do
        assert project.privacy == Map.get(expected_privacy, project.id, "internal")
      end

      small_overhead = privacy_query_count(small_enabled_queries) - privacy_query_count(small_disabled_queries)
      large_overhead = privacy_query_count(large_enabled_queries) - privacy_query_count(large_disabled_queries)

      assert privacy_query_count(omitted_queries) == privacy_query_count(large_disabled_queries)
      assert small_overhead in 1..2
      assert large_overhead == small_overhead
    end

    test "empty results add no privacy queries", ctx do
      inputs = %{space_id: Paths.space_id(ctx.small_space)}
      {disabled, disabled_queries} = measured_privacy_list(ctx.conn, Map.put(inputs, :include_privacy, false))
      {enabled, enabled_queries} = measured_privacy_list(ctx.conn, Map.put(inputs, :include_privacy, true))
      {omitted, omitted_queries} = measured_privacy_list(ctx.conn, inputs)

      assert disabled.projects == []
      assert enabled.projects == []
      assert omitted.projects == []
      assert privacy_query_count(enabled_queries) == privacy_query_count(disabled_queries)
      assert privacy_query_count(omitted_queries) == privacy_query_count(disabled_queries)
    end
  end

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = query(ctx.conn, [:projects, :list], %{})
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
        create_project(ctx, company_access: Binding.no_access())
      end)

      assert {200, res} = query(ctx.conn, [:projects, :list], %{space_id: ctx.space_id})
      assert length(res.projects) == 0

      project = create_project(ctx, company_access: Binding.view_access())

      assert {200, res} = query(ctx.conn, [:projects, :list], %{space_id: ctx.space_id})
      assert_projects(res, [project])
    end

    test "company members have access", ctx do
      create_project(ctx, company_access: Binding.no_access())
      projects = Enum.map(1..3, fn _ ->
        create_project(ctx, company_access: Binding.view_access())
      end)

      assert {200, res} = query(ctx.conn, [:projects, :list], %{space_id: ctx.space_id})
      assert_projects(res, projects)
    end

    test "space members have no access", ctx do
      add_person_to_space(ctx)

      Enum.each(1..3, fn _ ->
        create_project(ctx, space_access: Binding.no_access())
      end)

      assert {200, res} = query(ctx.conn, [:projects, :list], %{space_id: ctx.space_id})
      assert length(res.projects) == 0

      project = create_project(ctx, space_access: Binding.view_access())

      assert {200, res} = query(ctx.conn, [:projects, :list], %{space_id: ctx.space_id})
      assert_projects(res, [project])
    end

    test "space members have access", ctx do
      add_person_to_space(ctx)

      projects = Enum.map(1..3, fn _ ->
        create_project(ctx, space_access: Binding.view_access())
      end)

      assert {200, res} = query(ctx.conn, [:projects, :list], %{space_id: ctx.space_id})
      assert_projects(res, projects)
    end

    test "champions have access", ctx do
      champion = person_fixture_with_account(%{company_id: ctx.company.id})
      project = create_project(ctx, champion_id: champion.id)

      # champion's request
      account = Repo.preload(champion, :account).account
      conn = log_in_account(ctx.conn, account)

      assert {200, res} = query(conn, [:projects, :list], %{space_id: ctx.space_id})
      assert_projects(res, [project])

      # another user's request
      assert {200, res} = query(ctx.conn, [:projects, :list], %{space_id: ctx.space_id})
      assert length(res.projects) == 0
    end

    test "reviewers have access", ctx do
      reviewer = person_fixture_with_account(%{company_id: ctx.company.id})
      project = create_project(ctx, reviewer_id: reviewer.id)

      # reviewer's request
      account = Repo.preload(reviewer, :account).account
      conn = log_in_account(ctx.conn, account)

      assert {200, res} = query(conn, [:projects, :list], %{space_id: ctx.space_id})
      assert_projects(res, [project])

      # another user's request
      assert {200, res} = query(ctx.conn, [:projects, :list], %{space_id: ctx.space_id})
      assert length(res.projects) == 0
    end
  end

  describe "projects/list functionality" do
    setup :register_and_log_in_account

    test "calling with no input filters returns all projects from the company", ctx do
      project1 = project_fixture(company_id: ctx.company.id, name: "Project 1", creator_id: ctx.person.id, group_id: ctx.company.company_space_id)
      project2 = project_fixture(company_id: ctx.company.id, name: "Project 2", creator_id: ctx.person.id, group_id: ctx.company.company_space_id)
      project3 = project_fixture(company_id: ctx.company.id, name: "Project 3", creator_id: ctx.person.id, group_id: ctx.company.company_space_id)

      assert {200, res} = query(ctx.conn, [:projects, :list], %{})
      expected = [project1, project2, project3] |> Repo.preload(:task_board) |> serialize(level: :full) |> normalize_serialized_projects()
      assert res.projects == expected
    end

    test "include_champion", ctx do
      project = project_fixture(company_id: ctx.company.id, name: "Project 1", creator_id: ctx.person.id, group_id: ctx.company.company_space_id)
      project = Map.put(project, :champion_id, ctx.person.id)
      project = Map.put(project, :champion, ctx.person)

      assert {200, res} = query(ctx.conn, [:projects, :list], %{include_champion: true})
      expected = [project] |> Repo.preload(:task_board) |> serialize(level: :full) |> normalize_serialized_projects()
      assert res.projects == expected
    end

    test "include_reviewer", ctx do
      reviewer = person_fixture(%{company_id: ctx.company.id})

      project_fixture(
        company_id: ctx.company.id,
        name: "Project 1",
        creator_id: ctx.person.id,
        champion_id: ctx.person.id,
        reviewer_id: reviewer.id,
        group_id: ctx.company.company_space_id
      )

      assert {200, res} = query(ctx.conn, [:projects, :list], %{})

      assert length(res.projects) == 1
      refute hd(res.projects).reviewer

      assert {200, res} = query(ctx.conn, [:projects, :list], %{include_reviewer: true})

      assert length(res.projects) == 1
      assert hd(res.projects).reviewer == serialize(reviewer)
    end

    test "include_space", ctx do
      space = group_fixture(ctx.person, company_id: ctx.company.id, name: "Space 1")
      project_fixture(company_id: ctx.company.id, name: "Project 1", creator_id: ctx.person.id, group_id: space.id)

      assert {200, res} = query(ctx.conn, [:projects, :list], %{})
      assert res.projects |> hd() |> Map.get(:space) == nil

      assert {200, res} = query(ctx.conn, [:projects, :list], %{include_space: true})
      assert res.projects |> hd() |> Map.get(:space) == serialize(space, level: :essential)
    end

    test "include_goal", ctx do
      goal = goal_fixture(ctx.person, company_id: ctx.company.id, space_id: ctx.company.company_space_id)
      project = project_fixture(company_id: ctx.company.id, name: "Project 1", creator_id: ctx.person.id, group_id: ctx.company.company_space_id, goal_id: goal.id)
      project = Map.put(project, :goal, goal)

      assert {200, res} = query(ctx.conn, [:projects, :list], %{include_goal: true})
      expected = [project] |> Repo.preload(:task_board) |> serialize(level: :full) |> normalize_serialized_projects()
      assert res.projects == expected
    end

    test "if include_milestones is true, but there are no milestones it returns empty list and next_milestone = nil", ctx do
      project = project_fixture(company_id: ctx.company.id, name: "Project 1", creator_id: ctx.person.id, group_id: ctx.company.company_space_id)
      project = Map.put(project, :milestones, [])

      assert {200, res} = query(ctx.conn, [:projects, :list], %{include_milestones: true})
      expected = [project] |> Repo.preload(:task_board) |> serialize(level: :full) |> normalize_serialized_projects()
      assert res.projects == expected
    end

    test "if include_last_check_in is true, but there is no last check in, it returns nil", ctx do
      project = project_fixture(company_id: ctx.company.id, name: "Project 1", creator_id: ctx.person.id, group_id: ctx.company.company_space_id)

      assert {200, res} = query(ctx.conn, [:projects, :list], %{include_last_check_in: true})
      expected = [project] |> Repo.preload(:task_board) |> serialize(level: :full) |> normalize_serialized_projects()
      assert res.projects == expected
    end

    test "scope by space_id", ctx do
      space = group_fixture(ctx.person, company_id: ctx.company.id, name: "Space 1")
      project1 = project_fixture(company_id: ctx.company.id, name: "Project 1", creator_id: ctx.person.id, group_id: space.id)
      _project2 = project_fixture(company_id: ctx.company.id, name: "Project 2", creator_id: ctx.person.id, group_id: ctx.company.company_space_id)

      assert {200, res} = query(ctx.conn, [:projects, :list], %{space_id: Paths.space_id(space)})
      expected = [project1] |> Repo.preload(:task_board) |> serialize(level: :full) |> normalize_serialized_projects()
      assert res.projects == expected
    end
  end

  describe "linked goal visibility" do
    setup ctx do
      ctx =
        ctx
        |> Factory.setup()
        |> Factory.add_space(:space)
        |> Factory.add_goal(:restricted_goal, :space, name: "Restricted goal", company_access: Binding.no_access(), space_access: Binding.view_access())
        |> Factory.add_goal(:visible_goal, :space, name: "Visible goal", company_access: Binding.view_access())
        |> Factory.add_project(:restricted_goal_project, :space, goal: :restricted_goal, name: "A restricted goal project", company_access_level: Binding.view_access())
        |> Factory.add_project_contributor(:viewer, :restricted_goal_project, :as_person)
        |> Factory.add_project(:visible_goal_project, :space, goal: :visible_goal, name: "B visible goal project", company_access_level: Binding.view_access())
        |> Factory.add_project(:unlinked_project, :space, name: "C unlinked project", company_access_level: Binding.view_access())
        |> Factory.add_project(:hidden_project, :space, goal: :visible_goal, name: "D hidden project", company_access_level: Binding.no_access(), space_access_level: Binding.no_access())
        |> Factory.log_in_person(:viewer)

      {:ok, ctx}
    end

    test "keeps visible projects and hides restricted goal metadata for every include mode", ctx do
      for inputs <- [%{}, %{include_goal: false}, %{include_goal: true}] do
        assert {200, %{projects: projects}} = query(ctx.conn, [:projects, :list], inputs)
        assert Enum.map(projects, & &1.id) == Enum.map([ctx.restricted_goal_project, ctx.visible_goal_project, ctx.unlinked_project], &Paths.project_id/1)

        [restricted, visible, unlinked] = projects
        assert restricted.goal_id == nil
        assert restricted.goal == nil
        assert visible.goal_id == Paths.goal_id(ctx.visible_goal.id)

        if inputs[:include_goal] do
          assert visible.goal.id == Paths.goal_id(ctx.visible_goal)
          assert visible.goal.name == "Visible goal"
          assert visible.goal.status
          assert visible.goal.timeframe
        else
          assert visible.goal == nil
        end

        assert unlinked.goal_id == nil
        assert unlinked.goal == nil
      end

      assert Repo.get!(Operately.Projects.Project, ctx.restricted_goal_project.id).goal_id == ctx.restricted_goal.id
    end

    test "milestone project references only include visible goal identifiers", ctx do
      ctx =
        ctx
        |> Factory.add_project_milestone(:restricted_milestone, :restricted_goal_project)
        |> Factory.add_project_milestone(:visible_milestone, :visible_goal_project)

      assert {200, %{projects: [restricted, visible, _unlinked]}} = query(ctx.conn, [:projects, :list], %{include_milestones: true})

      restricted_project_id = Paths.project_id(ctx.restricted_goal_project)
      restricted_milestone_id = Paths.milestone_id(ctx.restricted_milestone)
      assert [%{id: ^restricted_milestone_id, project: %{id: ^restricted_project_id, goal_id: nil}}] = restricted.milestones
      assert %{id: ^restricted_milestone_id, project: %{id: ^restricted_project_id, goal_id: nil}} = restricted.next_milestone

      visible_project_id = Paths.project_id(ctx.visible_goal_project)
      visible_milestone_id = Paths.milestone_id(ctx.visible_milestone)
      visible_goal_id = Paths.goal_id(ctx.visible_goal.id)
      assert [%{id: ^visible_milestone_id, project: %{id: ^visible_project_id, goal_id: ^visible_goal_id}}] = visible.milestones
      assert %{id: ^visible_milestone_id, project: %{id: ^visible_project_id, goal_id: ^visible_goal_id}} = visible.next_milestone
    end

    test "shows goal identifier and requested metadata after goal access is granted", ctx do
      assert {:ok, _} = Operately.Groups.add_members(ctx.creator, ctx.space.id, [%{id: ctx.viewer.id, access_level: Binding.view_access()}])

      assert {200, %{projects: projects}} = query(ctx.conn, [:projects, :list], %{})
      assert hd(projects).goal_id == Paths.goal_id(ctx.restricted_goal.id)
      assert hd(projects).goal == nil

      assert {200, %{projects: projects}} = query(ctx.conn, [:projects, :list], %{include_goal: true})
      assert hd(projects).goal_id == Paths.goal_id(ctx.restricted_goal.id)
      assert hd(projects).goal.name == "Restricted goal"
      assert hd(projects).goal.status
      assert hd(projects).goal.timeframe
    end

    test "goal filter returns no projects for inaccessible and missing goals", ctx do
      missing_goal_id = Paths.goal_id(Ecto.UUID.generate())

      for goal_id <- [Paths.goal_id(ctx.restricted_goal), missing_goal_id], include_goal <- [false, true] do
        assert {200, %{projects: []}} = query(ctx.conn, [:projects, :list], %{goal_id: goal_id, include_goal: include_goal})
      end

      for include_goal <- [false, true] do
        assert {200, %{projects: projects}} = query(ctx.conn, [:projects, :list], %{goal_id: Paths.goal_id(ctx.visible_goal), include_goal: include_goal})
        assert Enum.map(projects, & &1.id) == [Paths.project_id(ctx.visible_goal_project)]
      end
    end
  end

  #
  # Helpers
  #

  defp measured_privacy_list(conn, inputs) do
    handler_id = {__MODULE__, make_ref()}
    caller = self()

    :telemetry.attach(
      handler_id,
      [:operately, :repo, :query],
      fn _, _, metadata, _ ->
        if self() == caller and metadata.source in ["access_contexts", "access_bindings"] and String.starts_with?(metadata.query, "SELECT") do
          send(caller, {:project_privacy_query, handler_id, metadata.source})
        end
      end,
      nil
    )

    try do
      assert {200, response} = query(conn, [:projects, :list], inputs)
      {response, collect_privacy_queries(handler_id)}
    after
      :telemetry.detach(handler_id)
    end
  end

  defp collect_privacy_queries(handler_id, sources \\ []) do
    receive do
      {:project_privacy_query, ^handler_id, source} -> collect_privacy_queries(handler_id, [source | sources])
    after
      0 -> sources
    end
  end

  defp privacy_query_count(sources), do: length(sources)

  defp create_project(ctx, opts) do
    company_access = Keyword.get(opts, :company_access, Binding.no_access())
    space_access = Keyword.get(opts, :space_access, Binding.no_access())
    champion_id = Keyword.get(opts, :champion_id, ctx.creator.id)
    reviewer_id = Keyword.get(opts, :reviewer_id, ctx.creator.id)

    project_fixture(%{
      company_id: ctx.company.id,
      creator_id: ctx.creator.id,
      champion_id: champion_id,
      reviewer_id: reviewer_id,
      group_id: ctx.space.id,
      company_access_level: company_access,
      space_access_level: space_access,
    })
  end

  defp assert_projects(res, projects) do
    assert length(res.projects) == length(projects)

    Enum.each(projects, fn p ->
      assert Enum.find(res.projects, &(&1.id == Paths.project_id(p)))
    end)
  end

  defp add_person_to_space(ctx) do
    Operately.Groups.add_members(ctx.person, ctx.space.id, [%{
      id: ctx.person.id,
      access_level: Binding.edit_access(),
    }])
  end

  defp normalize_serialized_projects(projects) when is_list(projects) do
    Enum.map(projects, fn project ->
      Map.update(project, :tasks_kanban_state, %{}, &normalize_tasks_kanban_state/1)
    end)
  end

  defp normalize_tasks_kanban_state(state) when is_map(state) do
    Enum.into(state, %{}, fn {key, ids} ->
      {normalize_tasks_kanban_state_key(key), ids}
    end)
  end

  defp normalize_tasks_kanban_state_key(key) when is_atom(key), do: key
  defp normalize_tasks_kanban_state_key(key) when is_binary(key), do: String.to_atom(key)
end
