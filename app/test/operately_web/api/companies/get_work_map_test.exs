defmodule OperatelyWeb.Api.Companies.GetWorkMapTest do
  use OperatelyWeb.TurboCase

  import Mock

  alias OperatelyWeb.Paths
  alias Operately.Access.Binding
  alias Operately.Operations.{GoalCheckIn, ProjectCheckIn}
  alias Operately.Support.RichText

  test "returns the last published check-in date for goals and projects", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_goal(:goal, :space)
      |> Factory.add_goal_update(:goal_update, :goal, :creator)
      |> Factory.add_project(:project, :space, goal: :goal)
      |> Factory.add_project_check_in(:check_in, :project, :creator)
      |> Factory.add_project(:without_check_in, :space)
      |> Factory.log_in_person(:creator)

    created_at = ~N[2026-10-01 10:00:00]
    goal_published_at = ~U[2026-10-02 15:00:00Z]
    project_published_at = ~U[2026-10-03 16:00:00Z]

    ctx.goal_update |> Ecto.Changeset.change(inserted_at: created_at, published_at: goal_published_at) |> Repo.update!()
    ctx.check_in |> Ecto.Changeset.change(inserted_at: created_at, published_at: project_published_at) |> Repo.update!()

    check_in_attrs = %{status: :caution, content: RichText.rich_text("Work in progress"), send_to_everyone: false, subscriber_ids: []}
    draft_attrs = Map.merge(check_in_attrs, %{post_as_draft: true, checklist: [], target_values: [], subscription_parent_type: :goal_update})

    scheduled_attrs =
      Map.merge(check_in_attrs, %{scheduled_at: Operately.Time.days_from_now(1), subscription_parent_type: :project_check_in})

    assert {:ok, %{state: :draft}} = GoalCheckIn.run(ctx.creator, ctx.goal, draft_attrs)
    assert {:ok, %{state: :scheduled}} = ProjectCheckIn.run(ctx.creator, ctx.project, scheduled_attrs)

    for scope <- [%{}, %{space_id: Paths.space_id(ctx.space)}] do
      assert {200, %{work_map: items}} = query(ctx.conn, [:companies, :get_work_map], scope)

      goal = Enum.find(items, &(&1.id == Paths.goal_id(ctx.goal)))
      assert goal.last_check_in_at == DateTime.to_iso8601(goal_published_at)
      assert [%{last_check_in_at: published_at}] = goal.children
      assert published_at == DateTime.to_iso8601(project_published_at)
      assert %{last_check_in_at: nil} = Enum.find(items, &(&1.id == Paths.project_id(ctx.without_check_in)))
    end
  end

  test "serializes project task completion separately from milestones", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.log_in_person(:creator)

    ctx = Factory.add_project_task(ctx, :task, nil, project_id: ctx.project.id)
    assert {200, %{work_map: [project]}} = query(ctx.conn, [:companies, :get_work_map], %{})
    assert project.task_completion == %{completed_count: 0, total_count: 1, percentage: 0}
    assert project.progress == 0
    assert project.milestones == []
  end

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = query(ctx.conn, [:companies, :get_work_map], %{})
    end

    test "returns 404 when the requested company does not exist", ctx do
      ctx = ctx |> Factory.setup() |> Factory.log_in_person(:creator)
      company_id = Operately.Companies.ShortId.generate() |> Operately.Companies.ShortId.encode!()
      conn = put_req_header(ctx.conn, "x-company-id", "missing-company-#{company_id}")

      assert {404, _} = query(conn, [:companies, :get_work_map], %{})
    end

    test "returns 404 when the company ID is invalid", ctx do
      ctx = ctx |> Factory.setup() |> Factory.log_in_person(:creator)
      conn = put_req_header(ctx.conn, "x-company-id", "invalid")

      assert {404, _} = query(conn, [:companies, :get_work_map], %{})
    end
  end

  describe "permissions - query root items" do
    @table [
      %{person: :company_member,  count: 1,   expected_items: [:public_project]},
      %{person: :space_member,    count: 3,   expected_items: [:public_project, :project1, :project2]},
      %{person: :creator,         count: 4,   expected_items: [:public_project, :project1, :project2, :secret_project]},
      %{person: :champion,        count: 4,   expected_items: [:public_project, :project1, :project2, :secret_project]},
    ]

    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_company_member(:company_member)
      |> Factory.add_space_member(:space_member, :space)
      |> Factory.add_space_member(:champion, :space)

      # Project hierarchy:
      # ├── public_project  (accessible to everyone)
      # ├── project1        (accessible to space members only)
      # ├── project2        (accessible to space members only)
      # └── secret_project  (accessible to admin and champion only)
      |> Factory.add_project(:public_project, :space)
      |> Factory.add_project(:project1, :space, company_access_level: Binding.no_access())
      |> Factory.add_project(:project2, :space, company_access_level: Binding.no_access())
      |> Factory.add_project(:secret_project, :space, [
        champion: :champion,
        company_access_level: Binding.no_access(),
        space_access_level: Binding.no_access(),
      ])
    end

    tabletest @table do
      test "#{@test.person} has access to #{Enum.map_join(@test.expected_items, ", ", &Atom.to_string/1)}", ctx do
        ctx = Factory.log_in_person(ctx, @test.person)
        expected_items = Enum.map(@test.expected_items, &Paths.goal_id(ctx[&1]))

        assert {200, res} = query(ctx.conn, [:companies, :get_work_map], %{})

        assert length(res.work_map) == @test.count
        Enum.each(res.work_map, fn item ->
          assert Enum.member?(expected_items, item.id)
        end)
      end
    end
  end

  describe "permissions - query nested items" do
    @table [
      %{person: :company_member,  count: 1,   expected_items: [:public_project]},
      %{person: :space_member,    count: 3,   expected_items: [:public_project, :project1, :project2]},
      %{person: :creator,         count: 4,   expected_items: [:public_project, :project1, :project2, :secret_project]},
      %{person: :champion,        count: 4,   expected_items: [:public_project, :project1, :project2, :secret_project]},
    ]

    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_company_member(:company_member)
      |> Factory.add_space_member(:space_member, :space)
      |> Factory.add_space_member(:champion, :space)
      |> Factory.add_goal(:parent_goal, :space)
      |> Factory.add_goal(:child_goal, :space, parent_goal: :parent_goal)

      # Project hierarchy:
      # parent_goal
      # └── child_goal
      #     ├── public_project  (accessible to everyone)
      #     ├── project1        (accessible to space members only)
      #     ├── project2        (accessible to space members only)
      #     └── secret_project  (accessible to champion only)
      |> Factory.add_project(:public_project, :space, goal: :child_goal)
      |> Factory.add_project(:project1, :space, goal: :child_goal, company_access_level: Binding.no_access())
      |> Factory.add_project(:project2, :space, goal: :child_goal, company_access_level: Binding.no_access())
      |> Factory.add_project(:secret_project, :space, [
        goal: :child_goal,
        champion: :champion,
        company_access_level: Binding.no_access(),
        space_access_level: Binding.no_access(),
      ])
    end

    tabletest @table do
      test "#{@test.person} has access to #{Enum.map_join(@test.expected_items, ", ", &Atom.to_string/1)}", ctx do
        ctx = Factory.log_in_person(ctx, @test.person)
        expected_items = Enum.map(@test.expected_items, &Paths.goal_id(ctx[&1]))

        assert {200, res} = query(ctx.conn, [:companies, :get_work_map], %{})

        # Find the parent goal in the result
        parent_item = Enum.find(res.work_map, &(&1.id == Paths.goal_id(ctx.parent_goal)))

        # Find the child goal in the parent's children
        child_item = Enum.find(parent_item.children, &(&1.id == Paths.goal_id(ctx.child_goal)))

        # Verify the projects under the child goal
        assert length(child_item.children) == @test.count
        Enum.each(child_item.children, fn item ->
          assert Enum.member?(expected_items, item.id)
        end)
      end
    end
  end

  describe "permissions - query goals" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_company_member(:company_member)
      |> Factory.add_space_member(:space_member, :space)
      |> Factory.add_space_member(:champion, :space)

      # Goal hierarchy:
      # public1             (accessible to everyone)
      # ├── public2         (accessible to everyone)
      # │   └── internal2   (accessible to space members only)
      # │       └── secret2 (accessible to admin and champion only)
      # └── internal1       (accessible to space members only)
      # secret1             (accessible to admin and champion only)
      |> Factory.add_goal(:public1, :space)
      |> Factory.add_goal(:public2, :space, parent_goal: :public1)
      |> Factory.add_goal(:internal1, :space, parent_goal: :public1, company_access: Binding.no_access())
      |> Factory.add_goal(:internal2, :space, parent_goal: :public2, company_access: Binding.no_access())
      |> Factory.add_goal(:secret1, :space, [
        champion: :champion,
        company_access: Binding.no_access(),
        space_access: Binding.no_access(),
      ])
      |> Factory.add_goal(:secret2, :space, [
        parent_goal: :internal2,
        champion: :champion,
        company_access: Binding.no_access(),
        space_access: Binding.no_access(),
      ])
    end

    test "company member has access to 2 public goals", ctx do
      ctx = Factory.log_in_person(ctx, :company_member)

      assert {200, res} = query(ctx.conn, [:companies, :get_work_map], %{})

      # Should see only public1 at the root level
      assert length(res.work_map) == 1
      public1 = Enum.find(res.work_map, &(&1.id == Paths.goal_id(ctx.public1)))

      # Should see only public2 as a child of public1
      assert length(public1.children) == 1
      public2 = Enum.find(public1.children, &(&1.id == Paths.goal_id(ctx.public2)))

      # public2 should have no visible children
      assert public2.children == []
    end

    test "space member has access to 4 public and internal goals", ctx do
      ctx = Factory.log_in_person(ctx, :space_member)

      assert {200, res} = query(ctx.conn, [:companies, :get_work_map], %{})

      # Should see only public1 at the root level
      assert length(res.work_map) == 1
      public1 = Enum.find(res.work_map, &(&1.id == Paths.goal_id(ctx.public1)))

      # Should see both public2 and internal1 as children of public1
      assert length(public1.children) == 2
      public2 = Enum.find(public1.children, &(&1.id == Paths.goal_id(ctx.public2)))
      internal1 = Enum.find(public1.children, &(&1.id == Paths.goal_id(ctx.internal1)))

      # internal1 should have no children
      assert internal1.children == []

      # public2 should have internal2 as a child
      assert length(public2.children) == 1
      internal2 = Enum.find(public2.children, &(&1.id == Paths.goal_id(ctx.internal2)))

      # internal2 should have no visible children
      assert internal2.children == []
    end

    @table [
      %{person: :creator},
      %{person: :champion},
    ]

    tabletest @table do
      test "#{@test.person} has access to all 6 goals including secret ones", ctx do
        ctx = Factory.log_in_person(ctx, @test.person)

        assert {200, res} = query(ctx.conn, [:companies, :get_work_map], %{})

        # Should see both public1 and secret1 at the root level
        assert length(res.work_map) == 2

        # Verify secret1 is visible and has no children
        secret1 = Enum.find(res.work_map, &(&1.id == Paths.goal_id(ctx.secret1)))
        assert secret1.children == []

        # Verify public1 is visible with both children
        public1 = Enum.find(res.work_map, &(&1.id == Paths.goal_id(ctx.public1)))
        assert length(public1.children) == 2

        # Verify both public2 and internal1 are children of public1
        public2 = Enum.find(public1.children, &(&1.id == Paths.goal_id(ctx.public2)))
        internal1 = Enum.find(public1.children, &(&1.id == Paths.goal_id(ctx.internal1)))

        # internal1 should have no children
        assert internal1.children == []

        # public2 should have internal2 as a child
        assert length(public2.children) == 1
        internal2 = Enum.find(public2.children, &(&1.id == Paths.goal_id(ctx.internal2)))

        # internal2 should have secret2 as a child
        assert length(internal2.children) == 1
        secret2 = Enum.find(internal2.children, &(&1.id == Paths.goal_id(ctx.secret2)))
        assert secret2.children == []
      end
    end
  end

  describe "functionality" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space1)
      |> Factory.add_space(:space2)
      |> Factory.add_space(:space3)
      |> Factory.add_goal(:goal1, :space1)
      |> Factory.add_goal(:goal2, :space1)
      |> Factory.add_project(:project1, :space1)
      |> Factory.add_project(:project2, :space2)
    end

    test "returns empty list when no matching items exist", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      # Query with a non-existent space_id
      assert {200, res} = query(ctx.conn, [:companies, :get_work_map], %{space_id: Paths.space_id(ctx.space3)})
      assert res.work_map == []
    end

    test "filters by space_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      # Query for space1
      assert {200, res} = query(ctx.conn, [:companies, :get_work_map], %{space_id: Paths.space_id(ctx.space1)})

      # Should return 3 items from space1
      assert length(res.work_map) == 3
      assert Enum.any?(res.work_map, &(&1.id == Paths.goal_id(ctx.goal1)))
      assert Enum.any?(res.work_map, &(&1.id == Paths.goal_id(ctx.goal2)))
      assert Enum.any?(res.work_map, &(&1.id == Paths.project_id(ctx.project1)))

      # Query for space2
      assert {200, res} = query(ctx.conn, [:companies, :get_work_map], %{space_id: Paths.space_id(ctx.space2)})

      # Should return 1 item from space2
      assert length(res.work_map) == 1
      assert Enum.any?(res.work_map, &(&1.id == Paths.project_id(ctx.project2)))
    end

    test "filters by parent_goal_id", ctx do
      ctx =
        ctx
        |> Factory.add_goal(:child_goal, :space1, parent_goal: :goal1)
        |> Factory.log_in_person(:creator)

      # Query for children of goal1
      assert {200, res} = query(ctx.conn, [:companies, :get_work_map], %{parent_goal_id: Paths.goal_id(ctx.goal1)})

      # Should return only the child goal
      assert length(res.work_map) == 1
      assert Enum.any?(res.work_map, &(&1.id == Paths.goal_id(ctx.child_goal)))
    end

    test "filters by owner_id", ctx do
      ctx =
        ctx
        |> Factory.add_company_member(:other_member)
        |> Factory.add_goal(:owned_goal, :space1, champion: :other_member)
        |> Factory.log_in_person(:creator)

      # Query for items owned by other_member
      assert {200, res} = query(ctx.conn, [:companies, :get_work_map], %{champion_id: Paths.person_id(ctx.other_member)})

      # Should return only the owned goal
      assert length(res.work_map) == 1
      assert Enum.any?(res.work_map, &(&1.id == Paths.goal_id(ctx.owned_goal)))
    end

    test "returns hierarchical structure", ctx do
      ctx =
        ctx
        |> Factory.add_goal(:parent_goal, :space1)
        |> Factory.add_goal(:child_goal, :space1, parent_goal: :parent_goal)
        |> Factory.add_project(:child_project, :space1, goal: :child_goal)
        |> Factory.log_in_person(:creator)

      assert {200, res} = query(ctx.conn, [:companies, :get_work_map], %{})

      # Find the parent goal in the result
      parent_item = Enum.find(res.work_map, &(&1.id == Paths.goal_id(ctx.parent_goal)))

      # Verify that the parent goal has the child goal as a child
      child_item = Enum.find(parent_item.children, &(&1.id == Paths.goal_id(ctx.child_goal)))

      # Verify that the child goal has the project as a child
      project_item = Enum.find(child_item.children, &(&1.id == Paths.project_id(ctx.child_project)))
      assert child_item.inserted_at == OperatelyWeb.Api.Serializer.serialize(ctx.child_goal.inserted_at)
      assert project_item.inserted_at == OperatelyWeb.Api.Serializer.serialize(ctx.child_project.inserted_at)
    end

    test "returns correct item_path for all item types", ctx do
      ctx =
        ctx
        |> Factory.log_in_person(:creator)
        |> Factory.add_project_milestone(:milestone, :project1)
        |> Factory.add_project_task(:project_task, :milestone)
        |> Factory.add_task_assignee(:project_task_assignee, :project_task, :creator)
        |> Factory.create_space_task(:space_task, :space1)
        |> Factory.add_task_assignee(:space_task_assignee, :space_task, :creator)

      # Test Goals and Projects via get_work_map
      assert {200, res} = query(ctx.conn, [:companies, :get_work_map], %{space_id: Paths.space_id(ctx.space1)})

      goal = Enum.find(res.work_map, &(&1.id == Paths.goal_id(ctx.goal1)))
      assert goal.item_path == Paths.goal_path(ctx.company, ctx.goal1)

      project = Enum.find(res.work_map, &(&1.id == Paths.project_id(ctx.project1)))
      assert project.item_path == Paths.project_path(ctx.company, ctx.project1)

      # Test Tasks via get_flat_work_map (since get_work_map doesn't return tasks)
      assert {200, res} = query(ctx.conn, [:companies, :get_flat_work_map], %{space_id: Paths.space_id(ctx.space1), include_tasks: true})

      project_task = Enum.find(res.work_map, &(&1.id == Paths.task_id(ctx.project_task)))
      assert project_task.item_path == Paths.project_task_path(ctx.company, ctx.project_task)

      space_task = Enum.find(res.work_map, &(&1.id == Paths.task_id(ctx.space_task)))
      assert space_task.item_path == Paths.space_task_path(ctx.company, ctx.space1, ctx.space_task)
    end

    test "successfully returns item without owner", ctx do
      ctx =
        ctx
        |> Factory.log_in_person(:creator)
        |> Factory.add_company_member(:champion)
        |> Factory.add_space(:space4)
        |> Factory.add_project(:project3, :space4, champion: :champion)

      assert {200, %{ work_map: _ = [item] }} = query(ctx.conn, [:companies, :get_work_map], %{space_id: Paths.space_id(ctx.space4)})

      assert item.id == Paths.project_id(ctx.project3)
      assert item.owner.id == Paths.person_id(ctx.champion)
      assert item.owner_path == Paths.person_path(ctx.company, ctx.champion)

      Factory.suspend_company_member(ctx, :champion)

      assert {200, %{ work_map: _ = [item] }} = query(ctx.conn, [:companies, :get_work_map], %{space_id: Paths.space_id(ctx.space4)})

      assert item.id == Paths.project_id(ctx.project3)
      refute item.owner
      refute item.owner_path
    end
  end

  describe "permissions - hidden space associations" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.add_space(:hidden_space, company_permissions: Binding.no_access())
      |> Factory.add_company_member(:company_member)
      |> Factory.add_goal(:goal, :hidden_space, champion: :company_member)
      |> Factory.add_project(:project, :hidden_space, champion: :company_member)
      |> Factory.log_in_person(:company_member)
    end

    test "returns nil space fields when user cannot access the space", ctx do
      assert {200, res} = query(ctx.conn, [:companies, :get_work_map], %{})

      goal = Enum.find(res.work_map, &(&1.id == Paths.goal_id(ctx.goal)))
      project = Enum.find(res.work_map, &(&1.id == Paths.project_id(ctx.project)))

      assert goal.space == nil
      assert goal.space_path == nil
      assert project.space == nil
      assert project.space_path == nil
    end
  end

  describe "goal targets and checklist" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_goal(:goal, :space, targets: [])
      |> Factory.add_goal_target(:target_b, :goal, name: "Retention", from: 0, to: 100, value: 40, unit: "%", index: 2)
      |> Factory.add_goal_target(:target_a, :goal, name: "Revenue", from: 0, to: 1000, value: 250, unit: "USD", index: 1)
      |> Factory.add_goal_check(:check_done, :goal, name: "Launch plan", completed: true)
      |> Factory.add_goal_check(:check_pending, :goal, name: "Hire lead", completed: false)
      |> Factory.add_project(:project, :space)
      |> Factory.log_in_person(:creator)
    end

    test "serializes targets and checklist for goals", ctx do
      assert {200, res} = query(ctx.conn, [:companies, :get_work_map], %{space_id: Paths.space_id(ctx.space)})

      goal = Enum.find(res.work_map, &(&1.id == Paths.goal_id(ctx.goal)))
      project = Enum.find(res.work_map, &(&1.id == Paths.project_id(ctx.project)))

      targets_by_name = Map.new(goal.targets, &{&1.name, &1})
      assert Map.keys(targets_by_name) |> Enum.sort() == ["Retention", "Revenue"]
      assert targets_by_name["Revenue"].value == 250.0
      assert targets_by_name["Revenue"].unit == "USD"
      assert targets_by_name["Retention"].value == 40.0

      checklist_by_name = Map.new(goal.checklist, &{&1.name, &1})
      assert Map.keys(checklist_by_name) |> Enum.sort() == ["Hire lead", "Launch plan"]
      assert checklist_by_name["Launch plan"].completed == true
      assert checklist_by_name["Hire lead"].completed == false

      assert project.targets == []
      assert project.checklist == []
    end

    test "returns empty lists when a goal has no targets or checklist", ctx do
      ctx =
        ctx
        |> Factory.add_goal(:empty_goal, :space, name: "Empty goal", targets: [])

      assert {200, res} = query(ctx.conn, [:companies, :get_work_map], %{space_id: Paths.space_id(ctx.space)})

      empty_goal = Enum.find(res.work_map, &(&1.id == Paths.goal_id(ctx.empty_goal)))

      assert empty_goal.targets == []
      assert empty_goal.checklist == []
    end
  end

  describe "project milestones" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_milestone(:milestone_a, :project, title: "Alpha")
      |> Factory.add_project_milestone(:milestone_b, :project, title: "Beta")
      |> Factory.add_project_milestone(:milestone_c, :project, title: "Gamma")
      |> Factory.log_in_person(:creator)
    end

    test "returns milestones in milestones_ordering_state order", ctx do
      reordered = [
        Paths.milestone_id(ctx.milestone_c),
        Paths.milestone_id(ctx.milestone_a),
        Paths.milestone_id(ctx.milestone_b)
      ]

      {:ok, _} = Operately.Projects.update_project(ctx.project, %{milestones_ordering_state: reordered})

      assert {200, res} = query(ctx.conn, [:companies, :get_work_map], %{space_id: Paths.space_id(ctx.space)})

      project = Enum.find(res.work_map, &(&1.id == Paths.project_id(ctx.project)))

      assert Enum.map(project.milestones, & &1.id) == reordered
      assert Enum.map(project.milestones, & &1.title) == ["Gamma", "Alpha", "Beta"]

      assert Enum.all?(project.milestones, fn milestone ->
               Map.keys(milestone) |> Enum.sort() ==
                 [:__typename, :id, :status, :timeframe, :title] |> Enum.sort()
             end)
    end

    test "with empty ordering state sorts by deadline then title", ctx do
      ctx =
        ctx
        |> Factory.add_project(:dated_project, :space)
        |> Factory.add_project_milestone(:late, :dated_project,
          title: "Zebra",
          status: :done,
          timeframe: %{
            contextual_end_date: Operately.ContextualDates.ContextualDate.create_day_date(~D[2026-09-15])
          }
        )
        |> Factory.add_project_milestone(:early, :dated_project,
          title: "Late title",
          status: :pending,
          timeframe: %{
            contextual_end_date: Operately.ContextualDates.ContextualDate.create_day_date(~D[2026-07-20])
          }
        )
        |> Factory.add_project_milestone(:mid, :dated_project,
          title: "Mid",
          status: :pending,
          timeframe: %{
            contextual_end_date: Operately.ContextualDates.ContextualDate.create_day_date(~D[2026-08-02])
          }
        )

      dated_project = Operately.Repo.reload(ctx.dated_project)
      {:ok, _} = Operately.Projects.update_project(dated_project, %{milestones_ordering_state: []})

      assert {200, res} = query(ctx.conn, [:companies, :get_work_map], %{space_id: Paths.space_id(ctx.space)})

      project = Enum.find(res.work_map, &(&1.id == Paths.project_id(ctx.dated_project)))

      assert Enum.map(project.milestones, & &1.title) == ["Late title", "Mid", "Zebra"]
    end
  end

  describe "completed work" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_goal(:goal, :space, name: "Completed goal", targets: [])
      |> Factory.add_goal_target(:target, :goal, name: "Target", from: 0, to: 100, value: 40, unit: "%", index: 1)
      |> Factory.add_goal_check(:check, :goal, name: "Check")
      |> Factory.add_project(:project, :space, name: "Completed project", goal: :goal)
      |> Factory.add_project_milestone(:milestone, :project, title: "Milestone")
      |> Factory.close_project(:project)
      |> Factory.close_goal(:goal)
      |> Factory.log_in_person(:creator)
    end

    test "preserves core fields and hierarchy without progress details", ctx do
      assert {200, res} = query(ctx.conn, [:companies, :get_work_map], %{space_id: Paths.space_id(ctx.space)})

      goal = Enum.find(res.work_map, &(&1.id == Paths.goal_id(ctx.goal)))
      assert goal.name == "Completed goal"
      assert goal.state == "closed"
      assert goal.status == "achieved"
      assert goal.progress == nil
      assert goal.next_step == ""
      assert goal.targets == []
      assert goal.checklist == []

      assert [project] = goal.children
      assert project.id == Paths.project_id(ctx.project)
      assert project.name == "Completed project"
      assert project.state == "closed"
      assert project.status == "achieved"
      assert project.progress == nil
      assert project.next_step == ""
      assert project.milestones == []
    end
  end

  @tag :parallel_failure
  test "parallel queue failure reaches the HTTP error handler", ctx do
    ctx = ctx |> Factory.setup() |> Factory.log_in_person(:creator)
    owner = self()
    error = %DBConnection.ConnectionError{reason: :queue_timeout, message: "private diagnostic"}

    with_mock Operately.Repo, [:passthrough],
      all: fn query ->
        if self() == owner, do: :meck.passthrough([query]), else: raise(error)
      end do
      ExUnit.CaptureLog.capture_log(fn ->
        {503, _, body} =
          Phoenix.ConnTest.assert_error_sent(503, fn ->
            Phoenix.ConnTest.dispatch(ctx.conn, OperatelyWeb.Endpoint, :get, "/api/v2/companies/get_work_map", %{})
          end)

        assert Jason.decode!(body)["code"] == "database_connection_queue_timeout"
      end)
    end
  end

  @tag :parallel_failure
  test "parallel unrelated failure reaches the HTTP error handler", ctx do
    ctx = ctx |> Factory.setup() |> Factory.log_in_person(:creator)
    owner = self()
    error = %RuntimeError{message: "private diagnostic"}

    with_mock Operately.Repo, [:passthrough],
      all: fn query ->
        if self() == owner, do: :meck.passthrough([query]), else: raise(error)
      end do
      ExUnit.CaptureLog.capture_log(fn ->
        conn = Phoenix.ConnTest.dispatch(ctx.conn, OperatelyWeb.Endpoint, :get, "/api/v2/companies/get_work_map", %{})
        assert conn.status == 500
        refute Map.has_key?(Jason.decode!(conn.resp_body), "code")
      end)
    end
  end

  @tag :parallel_failure
  test "external work-map requests return 503 for worker queue failures", ctx do
    ctx = ctx |> Factory.setup() |> Factory.add_api_token(:token, :creator)
    conn = Phoenix.ConnTest.build_conn() |> put_req_header("authorization", "Bearer #{ctx.token}")
    owner = self()
    error = %DBConnection.ConnectionError{reason: :queue_timeout, message: "private diagnostic"}

    with_mock Operately.Repo, [:passthrough],
      all: fn query -> if self() == owner, do: :meck.passthrough([query]), else: raise(error) end do
      ExUnit.CaptureLog.capture_log(fn ->
        {503, _, body} =
          Phoenix.ConnTest.assert_error_sent(503, fn ->
            Phoenix.ConnTest.dispatch(conn, OperatelyWeb.Endpoint, :get, "/api/external/v1/companies/get_work_map", %{})
          end)

        assert Jason.decode!(body)["code"] == "database_connection_queue_timeout"
      end)
    end
  end
end
