defmodule OperatelyWeb.Api.Goals.GetTest do
  alias Operately.Support.RichText
  alias Operately.Access.Binding
  alias OperatelyWeb.Paths

  use OperatelyWeb.TurboCase

  import Operately.PeopleFixtures
  import Operately.GroupsFixtures
  import Operately.GoalsFixtures
  import Operately.ProjectsFixtures
  import Operately.ResourceHubsFixtures
  import Operately.NotificationsFixtures
  import Operately.ActivitiesFixtures
  import Ecto.Query, only: [from: 2]

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = query(ctx.conn, [:goals, :get], %{})
    end

    test "returns 400 for extra query keys that are not existing atoms", ctx do
      assert {400, result} = query(ctx.conn, [:goals, :get], %{"zzq_unknown_input_field" => "1", id: "1"})
      assert result.message == "Unknown input field: zzq_unknown_input_field"
    end
  end

  describe "permissions" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})
      space = group_fixture(creator, %{company_id: ctx.company.id})

      Map.merge(ctx, %{space: space, creator: creator})
    end

    test "company members have no access", ctx do
      goal =
        goal_fixture(ctx.creator, %{
          space_id: ctx.space.id,
          company_access_level: Binding.no_access()
        })

      goal_id = Paths.goal_id(goal)

      assert {404, %{message: msg} = _res} = query(ctx.conn, [:goals, :get], %{id: goal_id})
      assert msg == "The requested resource was not found"
    end

    test "company members have access", ctx do
      goal =
        goal_fixture(ctx.creator, %{
          space_id: ctx.space.id,
          company_access_level: Binding.view_access()
        })

      goal_id = Paths.goal_id(goal)

      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: goal_id})
      assert res.goal.id == goal_id
    end

    test "space members have no access", ctx do
      add_person_to_space(ctx)

      goal =
        goal_fixture(ctx.creator, %{
          space_id: ctx.space.id,
          company_access_level: Binding.no_access(),
          space_access_level: Binding.no_access()
        })

      goal_id = Paths.goal_id(goal)

      assert {404, %{message: msg} = _res} = query(ctx.conn, [:goals, :get], %{id: goal_id, include_markdown: true})
      assert msg == "The requested resource was not found"
    end

    test "space members have access", ctx do
      add_person_to_space(ctx)

      goal =
        goal_fixture(ctx.creator, %{
          space_id: ctx.space.id,
          company_access_level: Binding.no_access(),
          space_access_level: Binding.view_access()
        })

      goal_id = Paths.goal_id(goal)

      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: goal_id})
      assert res.goal.id == goal_id
    end

    test "champions have access", ctx do
      champion = person_fixture_with_account(%{company_id: ctx.company.id})

      goal =
        goal_fixture(ctx.creator, %{
          space_id: ctx.space.id,
          champion_id: champion.id,
          company_access_level: Binding.no_access(),
          space_access_level: Binding.no_access()
        })

      goal_id = Paths.goal_id(goal)

      account = Repo.preload(champion, :account).account
      conn = log_in_account(ctx.conn, account)

      assert {404, _} = query(ctx.conn, [:goals, :get], %{id: goal_id})
      assert {200, res} = query(conn, [:goals, :get], %{id: goal_id})
      assert res.goal.id == goal_id
    end

    test "reviewers have access", ctx do
      reviewer = person_fixture_with_account(%{company_id: ctx.company.id})

      goal =
        goal_fixture(ctx.creator, %{
          space_id: ctx.space.id,
          reviewer_id: reviewer.id,
          company_access_level: Binding.no_access(),
          space_access_level: Binding.no_access()
        })

      goal_id = Paths.goal_id(goal)

      account = Repo.preload(reviewer, :account).account
      conn = log_in_account(ctx.conn, account)

      assert {404, _} = query(ctx.conn, [:goals, :get], %{id: goal_id})
      assert {200, res} = query(conn, [:goals, :get], %{id: goal_id})
      assert res.goal.id == goal_id
    end
  end

  describe "goals/get functionality" do
    setup :register_and_log_in_account

    test "when id is not provided", ctx do
      assert query(ctx.conn, [:goals, :get], %{}) == {400, %{error: "Bad request", message: "Missing required fields: id"}}
    end

    test "when goal does not exist", ctx do
      id = "goal-abc-#{Operately.ShortUuid.encode!(Ecto.UUID.generate())}"

      assert query(ctx.conn, [:goals, :get], %{id: id}) == not_found_response()
    end

    test "include_unread_notifications", ctx do
      goal = goal_fixture(ctx.person, company_id: ctx.company.id, space_id: ctx.company.company_space_id)
      a = activity_fixture(author_id: ctx.person.id, action: "goal_created", content: %{goal_id: goal.id})
      n = notification_fixture(person_id: ctx.person.id, read: false, activity_id: a.id)

      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(goal)})
      assert res.goal.notifications == []

      assert {200, res} =
               query(ctx.conn, [:goals, :get], %{
                 id: Paths.goal_id(goal),
                 include_unread_notifications: true
               })

      assert length(res.goal.notifications) == 1
      assert Serializer.serialize(n) == hd(res.goal.notifications)
    end

    test "with no includes", ctx do
      goal = goal_fixture(ctx.person, company_id: ctx.company.id, space_id: ctx.company.company_space_id)
      goal = Operately.Repo.preload(goal, [:parent_goal, :targets, :checks])

      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(goal)})
      assert res.goal == Serializer.serialize(goal, level: :full)
    end

    test "include_champion", ctx do
      goal = goal_fixture(ctx.person, company_id: ctx.company.id, space_id: ctx.company.company_space_id)

      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(goal)})
      assert res.goal.champion == nil

      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(goal), include_champion: true})
      assert res.goal.champion == Serializer.serialize(ctx.person, level: :essential)
    end

    test "include_resource_hub", ctx do
      goal = goal_fixture(ctx.person, company_id: ctx.company.id, space_id: ctx.company.company_space_id)
      resource_hub = default_resource_hub_for_goal(goal)

      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(goal)})
      refute res.goal.resource_hub

      assert {200, res} =
               query(ctx.conn, [:goals, :get], %{
                 id: Paths.goal_id(goal),
                 include_resource_hub: true
               })

      assert res.goal.resource_hub == Serializer.serialize(resource_hub)
      refute res.goal.resource_hub.goal
    end

    test "include_closed_by", ctx do
      goal = goal_fixture(ctx.person, company_id: ctx.company.id, space_id: ctx.company.company_space_id)

      # not requested
      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(goal)})
      assert res.goal.closed_by == nil

      # requested, but the goal is not closed
      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(goal), include_closed_by: true})
      assert res.goal.closed_by == nil

      retrospective = RichText.rich_text("Writing a retrospective")

      {:ok, goal} =
        Operately.Operations.GoalClosing.run(ctx.person, goal, %{
          success: "success",
          success_status: "achieved",
          content: retrospective,
          send_notifications_to_everyone: false,
          subscriber_ids: [],
          subscription_parent_type: :comment_thread
        })

      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(goal), include_closed_by: true})
      assert res.goal.closed_by == Serializer.serialize(ctx.person, level: :essential)
    end

    test "include_markdown loads the resources required by the markdown renderer", ctx do
      space = group_fixture(ctx.person, company_id: ctx.company.id, name: "Growth")
      reviewer = person_fixture(company_id: ctx.company.id, full_name: "Robin Reviewer", title: "VP Sales")

      goal =
        goal_fixture(ctx.person,
          company_id: ctx.company.id,
          space_id: space.id,
          name: "Increase Revenue",
          champion_id: ctx.person.id,
          reviewer_id: reviewer.id
        )

      project = project_fixture(%{
        company_id: ctx.company.id,
        creator_id: ctx.person.id,
        group_id: space.id,
        goal_id: goal.id,
        name: "Funnel Optimization"
      })

      _update = goal_update_fixture(ctx.person, goal)

      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(goal), include_markdown: true})

      assert res.markdown =~ "Space: #{space.name}"
      assert res.markdown =~ "Champion: #{ctx.person.full_name}"
      assert res.markdown =~ "Reviewer: #{reviewer.full_name}"
      assert res.markdown =~ "## Related Projects"
      assert res.markdown =~ project.name
      assert res.markdown =~ "## Check-ins"
    end

    test "Markdown includes only readable projects even when projects are omitted from the JSON response", ctx do
      ctx =
        ctx
        |> Map.put(:creator, ctx.company_creator)
        |> Factory.add_space(:space)
        |> Factory.add_goal(:goal, :space)
        |> Factory.add_project(:visible, :space, goal: :goal)
        |> Factory.add_project(:private, :space, goal: :goal, company_access_level: Binding.no_access(), space_access_level: Binding.no_access())

      assert {:error, :not_found} = Operately.Projects.Project.get(ctx.person, id: ctx.private.id)
      inputs = %{id: Paths.goal_id(ctx.goal), include_markdown: true, include_kpi_targets: false}
      assert {200, %{goal: %{projects: nil}, markdown: markdown}} = query(ctx.conn, [:goals, :get], inputs)
      assert markdown =~ ctx.visible.name
      assert markdown =~ ctx.visible.id
      refute markdown =~ ctx.private.name
      refute markdown =~ ctx.private.id

      assert {200, %{goal: %{projects: [project]}, markdown: with_projects}} = query(ctx.conn, [:goals, :get], Map.put(inputs, :include_projects, true))
      assert project.id == Paths.project_id(ctx.visible)
      assert with_projects =~ ctx.visible.id
      refute with_projects =~ ctx.private.name
      refute with_projects =~ ctx.private.id
    end

    test "include_last_check_in", ctx do
      goal = goal_fixture(ctx.person, company_id: ctx.company.id, space_id: ctx.company.company_space_id)

      # not requested
      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(goal)})
      assert res.goal.last_check_in == nil

      # requested, but the goal has no check-ins
      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(goal), include_last_check_in: true})
      assert res.goal.last_check_in == nil

      update = goal_update_fixture(ctx.person, goal)
      update = Operately.Repo.preload(update, [:goal, :author, [reactions: :author]])
      update = Operately.Goals.Update.preload_permissions(update, :can_view, ctx.person.id)

      goal = Operately.Goals.Goal.changeset(goal, %{last_update_id: update.id}) |> Operately.Repo.update!()

      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(goal), include_last_check_in: true})
      assert res.goal.last_check_in == Serializer.serialize(update, level: :full)
    end

    test "include_permissions", ctx do
      goal = goal_fixture(ctx.person, company_id: ctx.company.id, space_id: ctx.company.company_space_id)

      # not requested
      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(goal)})
      assert res.goal.permissions == nil

      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(goal), include_permissions: true})
      assert res.goal.permissions == Serializer.serialize(Operately.Goals.Permissions.calculate(Binding.full_access(), company_read_only: false), level: :full)
    end

    test "include_projects", ctx do
      goal = goal_fixture(ctx.person, company_id: ctx.company.id, space_id: ctx.company.company_space_id)

      # not requested
      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(goal)})
      assert res.goal.projects == nil

      # requested, but the goal has no projects
      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(goal), include_projects: true})
      assert res.goal.projects == []

      project1 = project_fixture(company_id: ctx.company.id, name: "Project 1", creator_id: ctx.person.id, group_id: ctx.company.company_space_id)
      project2 = project_fixture(company_id: ctx.company.id, name: "Project 2", creator_id: ctx.person.id, group_id: ctx.company.company_space_id)

      Operately.Operations.ProjectGoalConnection.run(ctx.person, project1, goal)
      Operately.Operations.ProjectGoalConnection.run(ctx.person, project2, goal)

      project1 = Operately.Repo.one(from p in Operately.Projects.Project, where: p.id == ^project1.id, preload: [:champion, :reviewer])
      project2 = Operately.Repo.one(from p in Operately.Projects.Project, where: p.id == ^project2.id, preload: [:champion, :reviewer])

      # requested, but the goal has no projects
      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(goal), include_projects: true})
      assert length(res.goal.projects) == 2
      expected1 = Serializer.serialize(project1, level: :full) |> normalize_serialized_project()
      expected2 = Serializer.serialize(project2, level: :full) |> normalize_serialized_project()
      assert Enum.find(res.goal.projects, fn p -> p.id == Paths.project_id(project1) end) == expected1
      assert Enum.find(res.goal.projects, fn p -> p.id == Paths.project_id(project2) end) == expected2
    end

    test "include_reviewer", ctx do
      goal = goal_fixture(ctx.person, company_id: ctx.company.id, space_id: ctx.company.company_space_id)

      # not requested
      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(goal)})
      assert res.goal.reviewer == nil

      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(goal), include_reviewer: true})
      assert res.goal.reviewer == Serializer.serialize(ctx.person, level: :essential)
    end

    test "include_space", ctx do
      goal = goal_fixture(ctx.person, company_id: ctx.company.id, space_id: ctx.company.company_space_id)

      # not requested
      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(goal)})
      assert res.goal.space == nil

      space = Operately.Groups.get_group!(ctx.company.company_space_id)

      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(goal), include_space: true})
      assert res.goal.space == Serializer.serialize(space, level: :essential)
    end

    test "include_targets", ctx do
      goal = goal_fixture(ctx.person, company_id: ctx.company.id, space_id: ctx.company.company_space_id)

      goal = Operately.Repo.preload(goal, :targets)

      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(goal)})
      assert res.goal.targets == Serializer.serialize(goal.targets, level: :essential)
    end

    test "include_access_levels", ctx do
      space = group_fixture(ctx.person)

      goal =
        goal_fixture(ctx.person, %{
          company_id: ctx.company.id,
          space_id: space.id,
          anonymous_access_level: Binding.view_access(),
          company_access_level: Binding.edit_access(),
          space_access_level: Binding.full_access()
        })

      # not requested
      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(goal)})
      refute res.goal.access_levels

      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(goal), include_access_levels: true})

      assert res.goal.access_levels.public == Binding.view_access()
      assert res.goal.access_levels.company == Binding.edit_access()
      assert res.goal.access_levels.space == Binding.full_access()
    end

    test "include_privacy", ctx do
      space = group_fixture(ctx.person)

      public_goal =
        goal_fixture(ctx.person, %{
          anonymous_access_level: Binding.view_access(),
          company_access_level: Binding.edit_access(),
          space_access_level: Binding.full_access(),
          company_id: ctx.company.id,
          space_id: space.id
        })

      internal_goal =
        goal_fixture(ctx.person, %{
          anonymous_access_level: Binding.no_access(),
          company_access_level: Binding.edit_access(),
          space_access_level: Binding.full_access(),
          company_id: ctx.company.id,
          space_id: space.id
        })

      confidential_goal =
        goal_fixture(ctx.person, %{
          anonymous_access_level: Binding.no_access(),
          company_access_level: Binding.no_access(),
          space_access_level: Binding.full_access(),
          company_id: ctx.company.id,
          space_id: space.id
        })

      secret_goal =
        goal_fixture(ctx.person, %{
          anonymous_access_level: Binding.no_access(),
          company_access_level: Binding.no_access(),
          space_access_level: Binding.no_access(),
          company_id: ctx.company.id,
          space_id: space.id
        })

      # not requested
      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(public_goal)})
      refute res.goal.privacy

      # requested
      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(public_goal), include_privacy: true})
      assert res.goal.privacy == "public"

      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(internal_goal), include_privacy: true})
      assert res.goal.privacy == "internal"

      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(confidential_goal), include_privacy: true})
      assert res.goal.privacy == "confidential"

      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(secret_goal), include_privacy: true})
      assert res.goal.privacy == "secret"
    end

    test "include_potential_subscribers", ctx do
      ctx =
        ctx
        |> Factory.add_company_member(:creator)
        |> Factory.add_company_member(:reviewer)
        |> Factory.add_space(:space)
        |> Factory.add_goal(:goal, :space, champion: :creator, reviewer: :reviewer)
        |> Factory.add_space_member(:member1, :space)
        |> Factory.add_space_member(:member2, :space)
        |> Factory.add_space_member(:member3, :space)
        |> Factory.log_in_person(:creator)

      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(ctx.goal)})

      refute res.goal.potential_subscribers

      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(ctx.goal), include_potential_subscribers: true})
      subs = res.goal.potential_subscribers

      assert length(subs) == 5

      [ctx.reviewer, ctx.creator]
      |> Enum.each(fn contrib ->
        candidate = Enum.find(subs, &(&1.person.id == Paths.person_id(contrib)))
        assert candidate.priority
      end)

      [ctx.member1, ctx.member2, ctx.member3]
      |> Enum.each(fn member ->
        candidate = Enum.find(subs, &(&1.person.id == Paths.person_id(member)))
        refute candidate.priority
      end)
    end

    test "include_potential_subscribers includes guests", ctx do
      ctx =
        ctx
        |> Factory.add_company_member(:creator)
        |> Factory.add_company_member(:reviewer)
        |> Factory.add_space(:space)
        |> Factory.add_goal(:goal, :space, champion: :creator, reviewer: :reviewer)
        |> Factory.add_space_member(:member1, :space)
        |> Factory.add_space_member(:member2, :space)
        |> Factory.add_space_member(:guest, :space, person_type: :guest)
        |> Factory.log_in_person(:creator)

      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(ctx.goal), include_potential_subscribers: true})

      subs = res.goal.potential_subscribers

      [ctx.reviewer, ctx.creator, ctx.member1, ctx.member2, ctx.guest]
      |> Enum.each(fn member ->
        assert Enum.find(subs, &(&1.person.id == Paths.person_id(member)))
      end)
    end

    test "include_space_members includes guests", ctx do
      ctx =
        ctx
        |> Factory.add_company_member(:creator)
        |> Factory.add_company_member(:reviewer)
        |> Factory.add_space(:space)
        |> Factory.add_goal(:goal, :space, champion: :creator, reviewer: :reviewer)
        |> Factory.add_space_member(:member1, :space)
        |> Factory.add_space_member(:member2, :space)
        |> Factory.add_space_member(:guest, :space, person_type: :guest)
        |> Factory.log_in_person(:creator)

      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(ctx.goal), include_space_members: true})
      members = res.goal.space.members

      [ctx.creator, ctx.member1, ctx.member2, ctx.guest]
      |> Enum.each(fn member ->
        assert Enum.find(members, &(&1.id == Paths.person_id(member)))
      end)
    end

    test "auth_preload resources are returned only with permissions", ctx do
      ctx =
        ctx
        |> Factory.add_company_member(:creator)
        |> Factory.add_company_member(:reviewer)
        |> Factory.add_company_member(:champion)
        |> Factory.add_space(:space)
        |> Factory.add_goal(:goal, :space,
          champion: :champion,
          reviewer: :reviewer,
          company_access: Binding.no_access(),
          space_access: Binding.no_access()
        )
        |> Factory.add_space_member(:member1, :space)
        |> Factory.add_space_member(:member2, :space)

      ctx_creator = Factory.log_in_person(ctx, :creator)

      assert {200, res} = query(ctx_creator.conn, [:goals, :get], %{
        id: Paths.goal_id(ctx.goal),
        include_space: true,
        include_space_members: true,
        include_potential_subscribers: true
      })

      assert res.goal.space
      assert Enum.find(res.goal.space.members, &(&1.id == Paths.person_id(ctx.creator)))
      assert Enum.find(res.goal.space.members, &(&1.id == Paths.person_id(ctx.member1)))
      assert Enum.find(res.goal.space.members, &(&1.id == Paths.person_id(ctx.member2)))
      assert length(res.goal.potential_subscribers) > 0

      ctx_champion = Factory.log_in_person(ctx, :champion)

      assert {200, res} = query(ctx_champion.conn, [:goals, :get], %{
        id: Paths.goal_id(ctx.goal),
        include_space: true,
        include_space_members: true,
        include_potential_subscribers: true
      })

      assert res.goal.id == Paths.goal_id(ctx.goal)
      assert res.goal.space == nil
      assert res.goal.potential_subscribers == []
    end
  end

  describe "parent goal access" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})
      space = group_fixture(creator, %{company_id: ctx.company.id})

      Map.merge(ctx, %{space: space, creator: creator})
    end

    test "parent goal is returned when user has access to it", ctx do
      parent_goal =
        goal_fixture(ctx.creator, %{
          space_id: ctx.space.id,
          company_access_level: Binding.view_access()
        })

      child_goal =
        goal_fixture(ctx.creator, %{
          space_id: ctx.space.id,
          parent_goal_id: parent_goal.id,
          company_access_level: Binding.view_access()
        })

      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(child_goal)})
      assert res.goal.parent_goal.id == Paths.goal_id(parent_goal)
    end

    test "parent goal is not returned when user has no access to it", ctx do
      parent_goal =
        goal_fixture(ctx.creator, %{
          name: "Restricted parent goal",
          space_id: ctx.space.id,
          company_access_level: Binding.no_access(),
          space_access_level: Binding.no_access()
        })

      child_goal =
        goal_fixture(ctx.creator, %{
          space_id: ctx.space.id,
          parent_goal_id: parent_goal.id,
          company_access_level: Binding.view_access()
        })

      # Verify the child goal has a parent goal in the database
      child_goal = Operately.Repo.preload(child_goal, :parent_goal)
      assert child_goal.parent_goal_id == parent_goal.id

      # But the API should not return the parent goal since user has no access
      assert {404, _} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(parent_goal)})
      assert {200, res} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(child_goal), include_markdown: true})
      assert res.goal.parent_goal == nil
      assert res.goal.parent_goal_id == nil
      refute res.markdown =~ parent_goal.name
    end
  end

  test "KPI progress follows the most recent period through corrections and deletions", ctx do
    import Operately.KpisFixtures
    alias Operately.Kpis

    ctx = ctx |> Factory.setup() |> Factory.add_space(:space) |> Factory.add_goal(:goal, :space, targets: []) |> Factory.log_in_person(:creator)
    kpi = kpi_fixture(ctx.creator, space_id: ctx.space.id)
    baseline = kpi_entry_fixture(ctx.creator, kpi, period: ~D[2026-10-01], value: 100)
    ctx = Factory.add_goal_target(ctx, :target, :goal, kpi_id: kpi.id, baseline_period: baseline.period, from: 100, to: 50, value: 100)
    latest = kpi_entry_fixture(ctx.creator, kpi, period: ~D[2026-12-01], value: 80)
    backdated = kpi_entry_fixture(ctx.creator, kpi, period: ~D[2026-11-01], value: 95)

    assert_reading = fn value, period, progress ->
      assert {200, %{goal: goal}} = query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(ctx.goal), include_markdown: true})
      assert [target] = goal.targets
      assert target[:value] == value
      assert target[:reading_period] == period
      assert target.kpi_name == kpi.name
      assert target.kpi_space_id == Paths.space_id(kpi.space_id)
      assert target.from == 100
      assert target.baseline_period == "2026-10-01"
      assert goal.progress_percentage == progress
    end

    assert {200, %{goal: %{targets: [], progress_percentage: 0}, markdown: markdown}} =
             query(ctx.conn, [:goals, :get], %{id: Paths.goal_id(ctx.goal), include_markdown: true, include_kpi_targets: false})

    refute markdown =~ ctx.target.name
    assert_reading.(80, "2026-12-01", 40)
    assert {:ok, _} = Kpis.edit_entry(ctx.creator, kpi, latest, %{value: 75})
    assert_reading.(75, "2026-12-01", 50)
    assert {:ok, _} = Kpis.delete_entry(ctx.creator, kpi, latest)
    assert_reading.(95, "2026-11-01", 10)
    assert {:ok, _} = Kpis.delete_entry(ctx.creator, kpi, backdated)
    assert {:ok, _} = Kpis.delete_entry(ctx.creator, kpi, baseline)
    assert_reading.(nil, nil, 0)
  end

  #
  # Helpers
  #

  defp add_person_to_space(ctx, person \\ nil) do
    Operately.Groups.add_members(ctx.person, ctx.space.id, [
      %{
        id: person || ctx.person.id,
        access_level: Binding.edit_access()
      }
    ])
  end

  defp normalize_serialized_project(project) when is_map(project) do
    Map.update(project, :tasks_kanban_state, %{}, &normalize_tasks_kanban_state/1)
  end

  defp normalize_tasks_kanban_state(nil), do: nil

  defp normalize_tasks_kanban_state(state) when is_map(state) do
    Enum.into(state, %{}, fn {key, ids} ->
      {normalize_tasks_kanban_state_key(key), ids}
    end)
  end

  defp normalize_tasks_kanban_state_key(key) when is_atom(key), do: key
  defp normalize_tasks_kanban_state_key(key) when is_binary(key), do: String.to_atom(key)
end
