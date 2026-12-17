defmodule OperatelyWeb.Api.Spaces.ListToolsTest do
  use OperatelyWeb.TurboCase

  import Mock

  import Operately.GroupsFixtures
  import Operately.ResourceHubsFixtures
  import Operately.MessagesFixtures
  import Operately.ProjectsFixtures
  import Operately.GoalsFixtures
  import Operately.TasksFixtures
  import Operately.KpisFixtures

  alias Operately.Access.Binding
  alias Operately.ProjectTemplates.ProjectTemplate

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = query(ctx.conn, [:spaces, :list_tools], %{})
    end
  end

  describe "goal parent access" do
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

      inputs = %{space_id: Paths.space_id(ctx.space)}

      for result <- [
            query(ctx.conn, [:spaces, :list_tools], inputs),
            external_query(ctx.conn, ctx.token, "spaces/list_tools", inputs)
          ] do
        assert {200, response} = result
        assert child = Enum.find(response.tools.goals, &(&1.id == Paths.goal_id(ctx.child)))
        assert child.parent_goal == nil
        assert child.parent_goal_id == nil
        refute inspect(response) =~ "Private parent marker"
        refute inspect(response) =~ Paths.goal_id(ctx.parent)
      end

      context = Operately.Access.get_context!(goal_id: ctx.parent.id)
      {:ok, _} = Operately.Access.bind_person(context, ctx.viewer.id, Binding.view_access())

      for result <- [
            query(ctx.conn, [:spaces, :list_tools], inputs),
            external_query(ctx.conn, ctx.token, "spaces/list_tools", inputs)
          ] do
        assert {200, response} = result
        assert child = Enum.find(response.tools.goals, &(&1.id == Paths.goal_id(ctx.child)))
        assert child.parent_goal_id == Paths.goal_id(ctx.parent)
        assert child.parent_goal.name == "Private parent marker"
      end
    end
  end

  describe "invalid space" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.add_company_member(:person)
      |> Factory.log_in_person(:person)
    end

    test "it returns 404 invalid id", ctx do
      assert {404, %{message: "The requested resource was not found"}} = query(ctx.conn, [:spaces, :list_tools], %{space_id: "a;b;c"})
    end
  end

  describe "permissions" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.add_company_member(:person)
      |> Factory.log_in_person(:person)
    end

    @space_table [
      %{company: :no_access, space: :no_access, expected: :forbidden},
      %{company: :no_access, space: :view_access, expected: :allowed},
      %{company: :no_access, space: :comment_access, expected: :allowed},
      %{company: :no_access, space: :edit_access, expected: :allowed},
      %{company: :no_access, space: :full_access, expected: :allowed},
      %{company: :view_access, space: :no_access, expected: :allowed},
      %{company: :comment_access, space: :no_access, expected: :allowed},
      %{company: :edit_access, space: :no_access, expected: :allowed},
      %{company: :full_access, space: :no_access, expected: :allowed}
    ]

    @project_table [
      %{company: :no_access, space: :no_access, project: :no_access, expected: :forbidden},
      %{company: :no_access, space: :no_access, project: :view_access, expected: :allowed},
      %{company: :no_access, space: :no_access, project: :comment_access, expected: :allowed},
      %{company: :no_access, space: :no_access, project: :edit_access, expected: :allowed},
      %{company: :no_access, space: :no_access, project: :full_access, expected: :allowed},
      %{company: :no_access, space: :view_access, project: :no_access, expected: :allowed},
      %{company: :no_access, space: :comment_access, project: :no_access, expected: :allowed},
      %{company: :no_access, space: :edit_access, project: :no_access, expected: :allowed},
      %{company: :no_access, space: :full_access, project: :no_access, expected: :allowed},
      %{company: :view_access, space: :no_access, project: :no_access, expected: :allowed},
      %{company: :comment_access, space: :no_access, project: :no_access, expected: :allowed},
      %{company: :edit_access, space: :no_access, project: :no_access, expected: :allowed},
      %{company: :full_access, space: :no_access, project: :no_access, expected: :allowed}
    ]

    tabletest @space_table do
      test "Resource Hubs - if caller has levels company=#{@test.company} and space=#{@test.space}, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx, @test.company, @test.space)
        resource_hub_fixture(ctx.creator, space)
        resource_hub_fixture(ctx.creator, space)

        assert {200, res} = query(ctx.conn, [:spaces, :list_tools], %{space_id: Paths.space_id(space)})

        case @test.expected do
          :forbidden ->
            assert length(res.tools.resource_hubs) == 0

          :allowed ->
            assert length(res.tools.resource_hubs) == 3
        end
      end
    end

    tabletest @space_table do
      test "Messages Boards - if caller has levels company=#{@test.company} and space=#{@test.space}, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx, @test.company)
        add_member(ctx, space, ctx.person, @test.space)
        messages_board_fixture(space.id)
        messages_board_fixture(space.id)

        assert {200, res} = query(ctx.conn, [:spaces, :list_tools], %{space_id: Paths.space_id(space)})

        case @test.expected do
          :forbidden ->
            assert length(res.tools.messages_boards) == 0

          :allowed ->
            # 2 munually created + 1 created with space
            assert length(res.tools.messages_boards) == 3
        end
      end
    end

    tabletest @project_table do
      test "Projects - if caller has levels company=#{@test.company}, space=#{@test.space}, project=#{@test.project}, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        create_project(ctx, space, @test.company, @test.space, @test.project)
        create_project(ctx, space, @test.company, @test.space, @test.project)

        assert {200, res} = query(ctx.conn, [:spaces, :list_tools], %{space_id: Paths.space_id(space)})

        case @test.expected do
          :forbidden ->
            assert length(res.tools.projects) == 0

          :allowed ->
            assert length(res.tools.projects) == 2
        end
      end
    end

    tabletest @space_table do
      test "Goals - if caller has levels company=#{@test.company}, space=#{@test.space}, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        create_goal(ctx, space, @test.company, @test.space)
        create_goal(ctx, space, @test.company, @test.space)

        assert {200, res} = query(ctx.conn, [:spaces, :list_tools], %{space_id: Paths.space_id(space)})

        case @test.expected do
          :forbidden ->
            assert length(res.tools.goals) == 0

          :allowed ->
            assert length(res.tools.goals) == 2
        end
      end
    end

    tabletest @space_table do
      test "Tasks - if caller has levels company=#{@test.company}, space=#{@test.space}, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx, @test.company)
        ctx = Map.put(ctx, :space, space)
        ctx = Factory.enable_space_tool(ctx, :space, :tasks)
        add_member(ctx, ctx.space, ctx.person, @test.space)

        task_fixture(%{creator_id: ctx.creator.id, space_id: ctx.space.id, name: "Task 1"})
        task_fixture(%{creator_id: ctx.creator.id, space_id: ctx.space.id, name: "Task 2"})

        assert {200, res} = query(ctx.conn, [:spaces, :list_tools], %{space_id: Paths.space_id(ctx.space)})

        case @test.expected do
          :forbidden ->
            assert length(res.tools.tasks) == 0

          :allowed ->
            assert length(res.tools.tasks) == 2
        end
      end
    end
  end

  describe "spaces/list_tools functionality" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.log_in_person(:creator)
      |> Factory.add_space(:space)
      |> Factory.enable_space_tool(:space, :tasks)
      |> Factory.add_project(:project1, :space)
      |> Factory.add_project(:project2, :space)
      |> Factory.add_goal(:goal1, :space)
      |> Factory.add_goal(:goal2, :space)
      |> Factory.preload(:goal1, [:targets, :parent_goal, :checks])
      |> Factory.preload(:goal2, [:targets, :parent_goal, :checks])
      |> Factory.add_resource_hub(:hub1, :space, :creator)
      |> Factory.add_resource_hub(:hub2, :space, :creator)
      |> Factory.add_folder(:folder1, :hub1)
      |> Factory.add_folder(:folder2, :hub1)
      |> Factory.add_folder(:folder3, :hub2)
      |> Factory.create_space_task(:task1, :space)
      |> Factory.create_space_task(:task2, :space)
    end

    test "list projects", ctx do
      assert {200, res} = query(ctx.conn, [:spaces, :list_tools], %{space_id: Paths.space_id(ctx.space)})

      assert length(res.tools.projects) == 2
      assert Enum.find(res.tools.projects, &(&1.id == Paths.project_id(ctx.project1)))
      assert Enum.find(res.tools.projects, &(&1.id == Paths.project_id(ctx.project2)))
    end

    test "list goals", ctx do
      assert {200, res} = query(ctx.conn, [:spaces, :list_tools], %{space_id: Paths.space_id(ctx.space)})

      assert length(res.tools.goals) == 2
      assert Enum.find(res.tools.goals, &(&1 == Serializer.serialize(ctx.goal1, level: :full)))
      assert Enum.find(res.tools.goals, &(&1 == Serializer.serialize(ctx.goal2, level: :full)))
    end

    test "list messages boards", ctx do
      default_board = Operately.Messages.get_messages_board!(space_id: ctx.space.id)
      ctx = Factory.add_company_member(ctx, :other_author)

      ctx =
        ctx
        |> Factory.add_messages_board(:board1, :space)
        |> Factory.add_messages_board(:board2, :space)
        |> Factory.add_message(:older_message, :board1)
        |> Factory.add_message(:newer_message, :board1, creator: ctx.other_author)
        |> Factory.add_message(:other_message, :board2)
        |> Factory.add_draft_message(:draft, :board1)
        |> Factory.preload(:older_message, :space)
        |> Factory.add_comment(:comment1, :older_message)
        |> Factory.add_comment(:comment2, :older_message)

      ctx.older_message |> Ecto.Changeset.change(published_at: ~U[2026-01-01 10:00:00Z]) |> Repo.update!()
      ctx.newer_message |> Ecto.Changeset.change(published_at: ~U[2026-01-01 11:00:00Z]) |> Repo.update!()

      assert {200, res} = query(ctx.conn, [:spaces, :list_tools], %{space_id: Paths.space_id(ctx.space)})
      assert length(res.tools.messages_boards) == 3

      boards =
        Map.new(res.tools.messages_boards, fn board ->
          {board.id, Enum.map(board.messages, &{&1.id, &1.comments_count, &1.author})}
        end)

      assert boards == %{
               Paths.messages_board_id(default_board) => [],
               Paths.messages_board_id(ctx.board1) => [
                 {Paths.message_id(ctx.newer_message), 0, Serializer.serialize(ctx.other_author)},
                 {Paths.message_id(ctx.older_message), 2, Serializer.serialize(ctx.creator)}
               ],
               Paths.messages_board_id(ctx.board2) => [{Paths.message_id(ctx.other_message), 0, Serializer.serialize(ctx.creator)}]
             }
    end

    test "discussion previews keep the newest seven published messages per board", ctx do
      ctx =
        ctx
        |> Factory.add_messages_board(:board1, :space)
        |> Factory.add_messages_board(:board2, :space)
        |> Factory.add_message(:other, :board2)
        |> Factory.add_draft_message(:draft, :board1)

      messages =
        for day <- 1..9 do
          message_fixture(ctx.creator.id, ctx.board1.id)
          |> Ecto.Changeset.change(published_at: Operately.Time.days_ago(day))
          |> Repo.update!()
        end

      inputs = %{space_id: Paths.space_id(ctx.space), discussion_preview: true}
      assert {200, res} = query(ctx.conn, [:spaces, :list_tools], inputs)
      boards = Map.new(res.tools.messages_boards, &{&1.id, &1.messages})
      preview = boards[Paths.messages_board_id(ctx.board1)]
      assert Enum.map(preview, & &1.id) == Enum.map(Enum.take(messages, 7), &Paths.message_id/1)
      assert hd(preview).author == Serializer.serialize(ctx.creator)
      assert hd(preview).comments_count == 0
      assert Enum.map(boards[Paths.messages_board_id(ctx.board2)], & &1.id) == [Paths.message_id(ctx.other)]

      assert {200, all} = query(ctx.conn, [:spaces, :list_tools], Map.delete(inputs, :discussion_preview))
      assert length(Enum.find(all.tools.messages_boards, &(&1.id == Paths.messages_board_id(ctx.board1))).messages) == 9
    end

    test "list resource hubs in position and creation order", ctx do
      [newer, older] = Enum.sort_by([ctx.hub1, ctx.hub2], & &1.id)
      newer |> Ecto.Changeset.change(position: 2, inserted_at: ~N[2021-01-01 00:00:00]) |> Repo.update!()
      older |> Ecto.Changeset.change(position: 2, inserted_at: ~N[2020-01-01 00:00:00]) |> Repo.update!()
      assert {200, res} = query(ctx.conn, [:spaces, :list_tools], %{space_id: Paths.space_id(ctx.space)})

      default = Repo.get!(Operately.ResourceHubs.ResourceHub, ctx.space.default_resource_hub_id)
      expected = Enum.map([default, older, newer], &Paths.resource_hub_id/1)
      assert Enum.map(res.tools.resource_hubs, & &1.id) == expected

      hub1 = Enum.find(res.tools.resource_hubs, &(&1.id == Paths.resource_hub_id(ctx.hub1)))
      assert length(hub1.nodes) == 2

      hub2 = Enum.find(res.tools.resource_hubs, &(&1.id == Paths.resource_hub_id(ctx.hub2)))
      assert length(hub2.nodes) == 1
    end

    test "list tasks", ctx do
      assert {200, res} = query(ctx.conn, [:spaces, :list_tools], %{space_id: Paths.space_id(ctx.space)})

      assert length(res.tools.tasks) == 2
      assert Enum.find(res.tools.tasks, &(&1.id == Paths.task_id(ctx.task1)))
      assert Enum.find(res.tools.tasks, &(&1.id == Paths.task_id(ctx.task2)))
    end

    test "excludes paused projects from the list", ctx do
      # Create an additional paused project using the factory
      ctx =
        ctx
        |> Factory.add_project(:project_paused, :space, name: "Paused Project")
        |> Factory.pause_project(:project_paused)

      assert {200, res} = query(ctx.conn, [:spaces, :list_tools], %{space_id: Paths.space_id(ctx.space)})

      # Should include only active projects
      assert length(res.tools.projects) == 2
      assert Enum.find(res.tools.projects, &(&1.id == Paths.project_id(ctx.project1)))
      assert Enum.find(res.tools.projects, &(&1.id == Paths.project_id(ctx.project2)))
      refute Enum.find(res.tools.projects, &(&1.id == Paths.project_id(ctx.project_paused)))
    end
  end

  describe "tools configuration" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.log_in_person(:creator)
      |> Factory.add_space(:space)
    end

    test "when tasks are disabled it returns an empty list", ctx do
      ctx =
        ctx
        |> Factory.disable_space_tool(:space, :tasks)
        |> Factory.create_space_task(:task1, :space)
        |> Factory.create_space_task(:task2, :space)

      assert {200, res} = query(ctx.conn, [:spaces, :list_tools], %{space_id: Paths.space_id(ctx.space)})
      assert length(res.tools.tasks) == 0
    end

    test "when discussions are disabled it returns an empty list", ctx do
      ctx =
        ctx
        |> Factory.disable_space_tool(:space, :discussions)
        |> Factory.add_messages_board(:board1, :space)
        |> Factory.add_messages_board(:board2, :space)

      assert {200, res} = query(ctx.conn, [:spaces, :list_tools], %{space_id: Paths.space_id(ctx.space)})
      assert length(res.tools.messages_boards) == 0
    end

    test "when resource hub is disabled it returns an empty list", ctx do
      ctx =
        ctx
        |> Factory.disable_space_tool(:space, :resource_hub)
        |> Factory.add_resource_hub(:hub1, :space, :creator)
        |> Factory.add_resource_hub(:hub2, :space, :creator)

      assert {200, res} = query(ctx.conn, [:spaces, :list_tools], %{space_id: Paths.space_id(ctx.space)})
      assert length(res.tools.resource_hubs) == 0
    end

    test "when templates are disabled it returns an empty list", ctx do
      ctx =
        ctx
        |> Factory.disable_space_tool(:space, :templates)
        |> Factory.add_project_template(:template, :space)

      assert {200, res} = query(ctx.conn, [:spaces, :list_tools], %{space_id: Paths.space_id(ctx.space)})
      assert res.tools.templates_enabled == false
      assert res.tools.templates == []
    end
  end

  describe "templates" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.log_in_person(:creator)
      |> Factory.add_space(:space)
    end

    test "returns active accessible templates in deterministic order with card counts", ctx do
      ctx =
        ctx
        |> Factory.add_project_template(:zeta, :space, name: "Zeta")
        |> Factory.add_project_template_milestone(:zeta_milestone, :zeta)
        |> Factory.add_project_template_task(:zeta_task, :zeta, milestone: :zeta_milestone)
        |> Factory.add_project_template(:alpha, :space, name: "Alpha")
        |> Factory.add_project_template_task(:alpha_task, :alpha)

      assert {200, res} = query(ctx.conn, [:spaces, :list_tools], %{space_id: Paths.space_id(ctx.space)})

      assert res.tools.templates_enabled == true
      assert Enum.map(res.tools.templates, & &1.name) == ["Alpha", "Zeta"]

      zeta = Enum.find(res.tools.templates, &(&1.id == Paths.project_template_id(ctx.zeta)))
      assert zeta.milestone_count == 1
      assert zeta.task_count == 1
    end

    test "omits archived templates", ctx do
      ctx = Factory.add_project_template(ctx, :template, :space)
      ctx.template |> ProjectTemplate.changeset(%{archived_at: DateTime.utc_now()}) |> Repo.update!()

      assert {200, res} = query(ctx.conn, [:spaces, :list_tools], %{space_id: Paths.space_id(ctx.space)})
      assert res.tools.templates == []
    end

    test "omits templates from inaccessible Spaces", ctx do
      ctx =
        ctx
        |> Factory.add_company_member(:viewer)
        |> Factory.add_space(:private_space, company_permissions: Binding.no_access())
        |> Factory.add_project_template(:template, :private_space)
        |> Factory.log_in_person(:viewer)

      assert {200, res} = query(ctx.conn, [:spaces, :list_tools], %{space_id: Paths.space_id(ctx.private_space)})
      assert res.tools.templates == []
    end

  end

  describe "kpis" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.log_in_person(:creator)
      |> Factory.add_space(:space)
      |> Factory.enable_space_tool(:space, :kpis)
    end

    test "omits another company's KPIs for browser and external API callers", ctx do
      foreign =
        %{}
        |> Factory.setup()
        |> Factory.add_space(:space)
        |> Factory.enable_space_tool(:space, :kpis)

      kpi = kpi_fixture(foreign.creator, space_id: foreign.space.id, name: "Confidential revenue")
      kpi_entry_fixture(foreign.creator, kpi, value: 123456.0)
      ctx = Factory.add_api_token(ctx, :token, :creator)
      inputs = %{space_id: Paths.space_id(foreign.space)}

      assert {200, res} = query(ctx.conn, [:spaces, :list_tools], inputs)
      assert res.tools.kpis == []

      assert {200, res} = external_query(ctx.conn, ctx.token, "spaces/list_tools", inputs)
      assert res.tools.kpis == []
    end

    test "omits inaccessible space KPIs while preserving independently accessible projects and goals", ctx do
      ctx =
        ctx
        |> Factory.add_company_member(:viewer)
        |> Factory.add_space(:private_space, company_permissions: Binding.no_access())
        |> Factory.enable_space_tool(:private_space, :kpis)
        |> Factory.add_project(:project, :private_space, company_access_level: Binding.no_access(), space_access_level: Binding.no_access())
        |> Factory.add_goal(:goal, :private_space, company_access: Binding.no_access(), space_access: Binding.no_access())
        |> Factory.log_in_person(:viewer)

      kpi = kpi_fixture(ctx.creator, space_id: ctx.private_space.id)
      kpi_entry_fixture(ctx.creator, kpi)

      project_context = Operately.Access.get_context!(project_id: ctx.project.id)
      goal_context = Operately.Access.get_context!(goal_id: ctx.goal.id)
      {:ok, _} = Operately.Access.bind_person(project_context, ctx.viewer.id, Binding.view_access())
      {:ok, _} = Operately.Access.bind_person(goal_context, ctx.viewer.id, Binding.view_access())

      assert {200, res} = query(ctx.conn, [:spaces, :list_tools], %{space_id: Paths.space_id(ctx.private_space)})
      assert res.tools.kpis == []
      assert Enum.map(res.tools.projects, & &1.id) == [Paths.project_id(ctx.project)]
      assert Enum.map(res.tools.goals, & &1.id) == [Paths.goal_id(ctx.goal)]
    end

    test "space viewers receive KPIs in name order with champions and entries", ctx do
      ctx =
        ctx
        |> Factory.add_company_member(:viewer)
        |> Factory.add_space(:private_space, company_permissions: Binding.no_access())
        |> Factory.enable_space_tool(:private_space, :kpis)
        |> Factory.log_in_person(:viewer)

      context = Operately.Access.get_context!(group_id: ctx.private_space.id)
      {:ok, _} = Operately.Access.bind_person(context, ctx.viewer.id, Binding.view_access())
      kpi_fixture(ctx.creator, space_id: ctx.private_space.id, name: "Zeta")
      kpi = kpi_fixture(ctx.creator, space_id: ctx.private_space.id, name: "Alpha")
      kpi_entry_fixture(ctx.creator, kpi, value: 42.0)

      assert {200, res} = query(ctx.conn, [:spaces, :list_tools], %{space_id: Paths.space_id(ctx.private_space)})
      assert Enum.map(res.tools.kpis, & &1.name) == ["Alpha", "Zeta"]
      assert hd(res.tools.kpis).champion.id == Paths.person_id(ctx.creator)
      assert hd(res.tools.kpis).latest_entry.value == 42.0
      assert Enum.map(hd(res.tools.kpis).entries, & &1.value) == [42.0]
    end

    test "each KPI carries its latest entry and the same recent history window as the KPIs tool", ctx do
      kpi = kpi_fixture(ctx.creator, space_id: ctx.space.id, name: "Sign-ups")

      Enum.each(1..15, fn day ->
        kpi_entry_fixture(ctx.creator, kpi, value: day * 1.0, period: Date.add(~D[2026-01-01], day))
      end)

      assert {200, res} = query(ctx.conn, [:spaces, :list_tools], %{space_id: Paths.space_id(ctx.space)})

      listed = Enum.find(res.tools.kpis, &(&1.id == Paths.kpi_id(kpi)))

      # The 12 most recent periods, oldest -> newest, so the space dashboard
      # sparkline plots the same series as the KPI list.
      assert length(listed.entries) == 12
      assert Enum.map(listed.entries, & &1.value) == Enum.map(4..15, &(&1 * 1.0))
      assert listed.latest_entry.value == 15.0
    end

    test "a KPI with no entries has a nil latest entry and no history", ctx do
      kpi = kpi_fixture(ctx.creator, space_id: ctx.space.id, name: "Fresh KPI")

      assert {200, res} = query(ctx.conn, [:spaces, :list_tools], %{space_id: Paths.space_id(ctx.space)})

      listed = Enum.find(res.tools.kpis, &(&1.id == Paths.kpi_id(kpi)))
      assert listed.latest_entry == nil
      assert listed.entries == []
    end

    test "when KPIs are disabled it returns an empty list", ctx do
      ctx = Factory.disable_space_tool(ctx, :space, :kpis)
      kpi_fixture(ctx.creator, space_id: ctx.space.id)

      assert {200, res} = query(ctx.conn, [:spaces, :list_tools], %{space_id: Paths.space_id(ctx.space)})

      assert res.tools.kpis_enabled == false
      assert res.tools.kpis == []
    end
  end

  test "includes active board summaries even when Tasks is disabled", ctx do
    ctx = ctx |> Factory.setup() |> Factory.add_space(:space) |> Factory.set_space_tools(:space, tasks_enabled: false) |> Factory.log_in_person(:creator)
    board = Repo.insert!(%Operately.Tasks.TaskBoard{space_id: ctx.space.id, name: "Other", position: 1})
    Repo.insert!(%Operately.Tasks.TaskBoard{space_id: ctx.space.id, name: "Archived", position: 2, archived_at: ~N[2026-01-01 00:00:00]})

    assert {200, %{tools: tools}} = query(ctx.conn, [:spaces, :list_tools], %{space_id: ctx.space.id})
    assert Enum.map(tools.task_boards, & &1.id) == Enum.map([ctx.space.default_task_board_id, board.id], &Operately.ShortUuid.encode!/1)
    assert Enum.map(tools.task_boards, & &1.is_default) == [true, false]
    assert tools.tasks == []
    refute tools.tasks_enabled

    ctx = ctx |> Factory.add_company_member(:outsider) |> Factory.log_in_person(:outsider)
    assert {200, %{tools: %{task_boards: []}}} = query(ctx.conn, [:spaces, :list_tools], %{space_id: ctx.space.id})
  end

  #
  # Helpers
  #

  defp create_space(ctx, company_permissions \\ :no_access) do
    group_fixture(ctx.creator, %{company_id: ctx.company.id, company_permissions: Binding.from_atom(company_permissions)})
  end

  defp create_space(ctx, company_members_level, space_members_level) do
    space = group_fixture(ctx.creator, %{company_id: ctx.company.id, company_permissions: Binding.from_atom(company_members_level)})

    if space_members_level != :no_access do
      {:ok, _} =
        Operately.Groups.add_members(ctx.creator, space.id, [
          %{
            id: ctx.person.id,
            access_level: Binding.from_atom(space_members_level)
          }
        ])
    end

    space
  end

  defp add_member(ctx, space, person, access_level) do
    {:ok, _} = Operately.Groups.add_members(ctx.creator, space.id, [%{id: person.id, access_level: Binding.from_atom(access_level)}])
  end

  def create_project(ctx, space, company_members_level, space_members_level, project_member_level) do
    project =
      project_fixture(%{
        company_id: ctx.company.id,
        creator_id: ctx.creator.id,
        group_id: space.id,
        company_access_level: Binding.from_atom(company_members_level),
        space_access_level: Binding.from_atom(space_members_level)
      })

    if space_members_level != :no_access do
      {:ok, _} =
        Operately.Groups.add_members(ctx.creator, space.id, [
          %{
            id: ctx.person.id,
            access_level: Binding.from_atom(space_members_level)
          }
        ])
    end

    if project_member_level != :no_access do
      {:ok, _} =
        Operately.Projects.create_contributor(ctx.creator, %{
          project_id: project.id,
          person_id: ctx.person.id,
          permissions: Binding.from_atom(project_member_level),
          responsibility: "some responsibility"
        })
    end

    project
  end

  def create_goal(ctx, space, company_members_level, space_members_level) do
    goal =
      goal_fixture(ctx.creator, %{
        space_id: space.id,
        company_access_level: Binding.from_atom(company_members_level),
        space_access_level: Binding.from_atom(space_members_level)
      })

    if space_members_level != :no_access do
      {:ok, _} =
        Operately.Groups.add_members(ctx.creator, space.id, [
          %{
            id: ctx.person.id,
            access_level: Binding.from_atom(space_members_level)
          }
        ])
    end

    goal
  end

  @tag :parallel_failure
  test "parallel queue failure reaches the HTTP error handler", ctx do
    ctx = ctx |> Factory.setup() |> Factory.add_space(:space) |> Factory.log_in_person(:creator)
    owner = self()
    error = %DBConnection.ConnectionError{reason: :queue_timeout, message: "private diagnostic"}

    with_mock Operately.Repo, [:passthrough],
      all: fn query ->
        if self() == owner, do: :meck.passthrough([query]), else: raise(error)
      end do
      ExUnit.CaptureLog.capture_log(fn ->
        {503, _, body} =
          Phoenix.ConnTest.assert_error_sent(503, fn ->
            Phoenix.ConnTest.dispatch(ctx.conn, OperatelyWeb.Endpoint, :get, "/api/v2/spaces/list_tools", %{space_id: Paths.space_id(ctx.space)})
          end)

        assert Jason.decode!(body)["code"] == "database_connection_queue_timeout"
      end)
    end
  end

  @tag :parallel_failure
  test "parallel unrelated failure reaches the HTTP error handler", ctx do
    ctx = ctx |> Factory.setup() |> Factory.add_space(:space) |> Factory.log_in_person(:creator)
    owner = self()
    error = %RuntimeError{message: "private diagnostic"}

    with_mock Operately.Repo, [:passthrough],
      all: fn query ->
        if self() == owner, do: :meck.passthrough([query]), else: raise(error)
      end do
      ExUnit.CaptureLog.capture_log(fn ->
        conn = Phoenix.ConnTest.dispatch(ctx.conn, OperatelyWeb.Endpoint, :get, "/api/v2/spaces/list_tools", %{space_id: Paths.space_id(ctx.space)})
        assert conn.status == 500
        refute Map.has_key?(Jason.decode!(conn.resp_body), "code")
      end)
    end
  end
end
