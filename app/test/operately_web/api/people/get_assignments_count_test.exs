defmodule OperatelyWeb.Api.People.GetAssignmentsCountTest do
  use OperatelyWeb.TurboCase

  import Mock

  import Operately.KpisFixtures

  alias Operately.Repo
  alias Operately.Goals.{Goal, Update}
  alias Operately.Projects.{Project, CheckIn}
  alias Operately.ContextualDates.ContextualDate

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = query(ctx.conn, [:people, :get_assignments_count], %{})
    end
  end

  describe "get_assignments_count" do
    setup ctx, do: set_up(ctx)

    test "returns 0 when there are no pending assignments", ctx do
      create_project(ctx, gen_future_date(3))
      create_goal(ctx.person, ctx.company, gen_future_date(3))

      assert {200, %{count: count}} = query(ctx.conn, [:people, :get_assignments_count], %{})
      assert count == 0
    end

    test "counts pending assignments from all sources", ctx do
      # SHOULD COUNT (one from each of the ten categories)
      # 1. Pending project check-in
      create_project(ctx, gen_past_date(3))

      # 2. Pending goal update
      create_goal(ctx.person, ctx.company, gen_past_date(3))

      # 3. Pending task
      project_for_task = create_project(ctx, gen_future_date(3))

      todo = Enum.find(Operately.Projects.Project.task_statuses(project_for_task), &(&1.color == :gray)) |> Map.from_struct()
      done = Enum.find(Operately.Projects.Project.task_statuses(project_for_task), &(&1.color == :green)) |> Map.from_struct()

      create_task(project_for_task, ctx.person, %{
        task_status: todo,
        due_date: ContextualDate.create_day_date(Date.utc_today())
      })

      # 4. Pending milestone
      project_for_milestone = create_project(ctx, gen_future_date(3))

      create_milestone(project_for_milestone, %{
        status: :pending,
        timeframe: %{
          contextual_start_date: ContextualDate.create_day_date(Date.utc_today()),
          contextual_end_date: ContextualDate.create_day_date(Date.utc_today())
        }
      })

      # 5. Pending check-in acknowledgement
      reviewer_project = create_project(ctx, gen_future_date(3), %{reviewer_id: ctx.person.id, creator_id: ctx.another_person.id})
      create_check_in(reviewer_project)

      # 6. Pending goal update acknowledgement
      reviewer_goal = create_goal(ctx.another_person, ctx.company, gen_future_date(3), %{reviewer_id: ctx.person.id})
      create_update(ctx.another_person, reviewer_goal)

      # 7. Pending space task
      ctx =
        ctx
        |> Factory.create_space_task(:space_task, :space, due_date: ContextualDate.create_day_date(Date.utc_today()))
        |> Factory.add_task_assignee(:space_task_assignee, :space_task, :person)

      # 8. Pending project retrospective acknowledgement
      ctx =
        ctx
        |> Factory.add_project(:retrospective_project, :space, champion: :another_person, reviewer: :person)
        |> Factory.close_project(:retrospective_project, author: :another_person)

      # 9. Pending goal retrospective acknowledgement
      ctx =
        ctx
        |> Factory.add_goal(:retrospective_goal, :space, champion: :another_person, reviewer: :person)
        |> Factory.close_goal(:retrospective_goal, author: :another_person)

      # 10. Pending KPI update
      kpi_fixture(ctx.person, space_id: ctx.space.id, champion_id: ctx.person.id, cadence: :monthly)

      # --- SHOULD NOT COUNT ---
      # Project check-in in the future
      create_project(ctx, gen_future_date(3))
      # Closed project
      create_project(ctx, gen_past_date(3)) |> close_project()
      # Goal update in the future
      create_goal(ctx.person, ctx.company, gen_future_date(3))
      # Completed task
      create_task(project_for_task, ctx.person, %{task_status: done})
      # Completed milestone
      create_milestone(project_for_milestone, %{status: :done})
      # Upcoming task
      create_task(project_for_task, ctx.person, %{
        task_status: todo,
        due_date: ContextualDate.create_day_date(Date.add(Date.utc_today(), 5))
      })

      # Upcoming milestone
      create_milestone(project_for_milestone, %{
        status: :pending,
        timeframe: %{
          contextual_start_date: ContextualDate.create_day_date(Date.utc_today()),
          contextual_end_date: ContextualDate.create_day_date(Date.add(Date.utc_today(), 5))
        }
      })

      # Assignment for another person
      create_goal(ctx.another_person, ctx.company, gen_past_date(3))
      # Draft check-in acknowledgements
      draft_project = create_project(ctx, gen_future_date(3), %{reviewer_id: ctx.person.id, creator_id: ctx.another_person.id})
      create_check_in(draft_project, state: :draft)
      draft_goal = create_goal(ctx.another_person, ctx.company, gen_future_date(3), %{reviewer_id: ctx.person.id})
      create_update(ctx.another_person, draft_goal, post_as_draft: true)

      assert {200, %{count: count}} = query(ctx.conn, [:people, :get_assignments_count], %{})
      assert count == 10
    end

    test "counts a pending KPI until its champion logs the current period", ctx do
      kpi = kpi_fixture(ctx.person, space_id: ctx.space.id, champion_id: ctx.person.id, cadence: :monthly)

      assert {200, %{count: 1}} = query(ctx.conn, [:people, :get_assignments_count], %{})

      {period_start, _period_end} = Operately.Assignments.KpiSchedule.current_period(kpi.cadence)
      kpi_entry_fixture(ctx.person, kpi, period: period_start)

      assert {200, %{count: 0}} = query(ctx.conn, [:people, :get_assignments_count], %{})
    end
  end

  describe "get_assignments_count tasks" do
    setup ctx, do: set_up(ctx)

    test "includes tasks past due", ctx do
      project_for_task = create_project(ctx, gen_future_date(3))

      create_task(project_for_task, ctx.person, %{
        status: "todo",
        due_date: ContextualDate.create_day_date(gen_past_date(3))
      })

      assert {200, %{count: count}} = query(ctx.conn, [:people, :get_assignments_count], %{})
      assert count == 1
    end

    test "includes tasks due to today and tomorrow", ctx do
      project_for_task = create_project(ctx, gen_future_date(3))

      create_task(project_for_task, ctx.person, %{
        status: "todo",
        due_date: ContextualDate.create_day_date(Date.utc_today())
      })

      create_task(project_for_task, ctx.person, %{
        status: "todo",
        due_date: ContextualDate.create_day_date(tomorrow_date())
      })

      assert {200, %{count: count}} = query(ctx.conn, [:people, :get_assignments_count], %{})
      assert count == 2
    end

    test "doesn't include tasks due to more than tomorrow", ctx do
      project_for_task = create_project(ctx, gen_future_date(3))

      create_task(project_for_task, ctx.person, %{
        status: "todo",
        due_date: ContextualDate.create_day_date(gen_future_date(2))
      })

      create_task(project_for_task, ctx.person, %{
        status: "todo",
        due_date: ContextualDate.create_day_date(gen_future_date(3))
      })

      assert {200, %{count: count}} = query(ctx.conn, [:people, :get_assignments_count], %{})
      assert count == 0
    end

    test "includes tasks with pending, todo and in_progress status", ctx do
      project_for_task = create_project(ctx, gen_future_date(3))

      create_task(project_for_task, ctx.person, %{
        status: "pending",
        due_date: ContextualDate.create_day_date(Date.utc_today())
      })

      create_task(project_for_task, ctx.person, %{
        status: "todo",
        due_date: ContextualDate.create_day_date(Date.utc_today())
      })

      create_task(project_for_task, ctx.person, %{
        status: "in_progress",
        due_date: ContextualDate.create_day_date(Date.utc_today())
      })

      assert {200, %{count: count}} = query(ctx.conn, [:people, :get_assignments_count], %{})
      assert count == 3
    end

    test "doesn't include tasks with done and canceled status", ctx do
      project_for_task = create_project(ctx, gen_future_date(3))

      done = Enum.find(Operately.Projects.Project.task_statuses(project_for_task), &(&1.color == :green)) |> Map.from_struct()
      canceled = Enum.find(Operately.Projects.Project.task_statuses(project_for_task), &(&1.color == :red)) |> Map.from_struct()

      create_task(project_for_task, ctx.person, %{
        task_status: done,
        due_date: ContextualDate.create_day_date(Date.utc_today())
      })

      create_task(project_for_task, ctx.person, %{
        task_status: canceled,
        due_date: ContextualDate.create_day_date(Date.utc_today())
      })

      assert {200, %{count: count}} = query(ctx.conn, [:people, :get_assignments_count], %{})
      assert count == 0
    end
  end

  describe "get_assignments_count project check-ins" do
    setup ctx, do: set_up(ctx)

    test "includes projects with overdue check-ins", ctx do
      create_project(ctx, gen_past_date(3))

      assert {200, %{count: count}} = query(ctx.conn, [:people, :get_assignments_count], %{})
      assert count == 1
    end

    test "includes projects with check-ins due to today and tomorrow", ctx do
      create_project(ctx, gen_future_date(0))
      create_project(ctx, gen_past_date(1))

      assert {200, %{count: count}} = query(ctx.conn, [:people, :get_assignments_count], %{})
      assert count == 2
    end

    test "doesn't include check-ins scheduled in the future", ctx do
      create_project(ctx, gen_future_date(3))
      create_project(ctx, gen_future_date(2))

      assert {200, %{count: count}} = query(ctx.conn, [:people, :get_assignments_count], %{})
      assert count == 0
    end

    test "doesn't include closed projects", ctx do
      create_project(ctx, gen_past_date(3))
      |> close_project()

      assert {200, %{count: count}} = query(ctx.conn, [:people, :get_assignments_count], %{})
      assert count == 0
    end
  end

  describe "get_assignments_count project check-in acknowledgements" do
    setup ctx, do: set_up(ctx)

    test "includes unacknowledged check-ins for reviewers", ctx do
      reviewer_project =
        create_project(ctx, gen_future_date(3), %{
          creator_id: ctx.another_person.id,
          champion_id: ctx.another_person.id,
          reviewer_id: ctx.person.id
        })

      create_check_in(reviewer_project)

      assert {200, %{count: count}} = query(ctx.conn, [:people, :get_assignments_count], %{})
      assert count == 1
    end

    test "doesn't include acknowledged check-ins", ctx do
      reviewer_project =
        create_project(ctx, gen_future_date(3), %{
          creator_id: ctx.another_person.id,
          champion_id: ctx.another_person.id,
          reviewer_id: ctx.person.id
        })

      reviewer_project
      |> create_check_in()
      |> acknowledge_check_in(ctx.person)

      assert {200, %{count: count}} = query(ctx.conn, [:people, :get_assignments_count], %{})
      assert count == 0
    end

    test "doesn't include check-ins where the reviewer is the author", ctx do
      create_project(ctx, gen_future_date(3), %{reviewer_id: ctx.person.id})
      |> create_check_in()

      assert {200, %{count: count}} = query(ctx.conn, [:people, :get_assignments_count], %{})
      assert count == 0
    end
  end

  describe "get_assignments_count goal updates" do
    setup ctx, do: set_up(ctx)

    test "includes goals with overdue updates", ctx do
      create_goal(ctx.person, ctx.company, gen_past_date(3))

      assert {200, %{count: count}} = query(ctx.conn, [:people, :get_assignments_count], %{})
      assert count == 1
    end

    test "includes goals with updates due to today and tomorrow", ctx do
      create_goal(ctx.person, ctx.company, gen_past_date(0))
      create_goal(ctx.person, ctx.company, gen_past_date(1))

      assert {200, %{count: count}} = query(ctx.conn, [:people, :get_assignments_count], %{})
      assert count == 2
    end

    test "doesn't include goals with updates scheduled in the future", ctx do
      create_goal(ctx.person, ctx.company, gen_future_date(3))
      create_goal(ctx.person, ctx.company, gen_future_date(2))

      assert {200, %{count: count}} = query(ctx.conn, [:people, :get_assignments_count], %{})
      assert count == 0
    end

    test "doesn't include goals owned by someone else", ctx do
      create_goal(ctx.another_person, ctx.company, gen_past_date(3))

      assert {200, %{count: count}} = query(ctx.conn, [:people, :get_assignments_count], %{})
      assert count == 0
    end
  end

  describe "get_assignments_count goal update acknowledgements" do
    setup ctx, do: set_up(ctx)

    test "includes unacknowledged goal updates for reviewers", ctx do
      goal =
        create_goal(ctx.another_person, ctx.company, gen_future_date(3), %{
          reviewer_id: ctx.person.id,
          champion_id: ctx.another_person.id
        })

      create_update(ctx.another_person, goal)

      assert {200, %{count: count}} = query(ctx.conn, [:people, :get_assignments_count], %{})
      assert count == 1
    end

    test "doesn't include acknowledged goal updates", ctx do
      goal =
        create_goal(ctx.another_person, ctx.company, gen_future_date(3), %{
          reviewer_id: ctx.person.id,
          champion_id: ctx.another_person.id
        })

      goal_update = create_update(ctx.another_person, goal)
      acknowledge_goal_update(goal_update, ctx.person)

      assert {200, %{count: count}} = query(ctx.conn, [:people, :get_assignments_count], %{})
      assert count == 0
    end

    test "doesn't include goal updates authored by the reviewer", ctx do
      goal = create_goal(ctx.person, ctx.company, gen_future_date(3))
      create_update(ctx.person, goal)

      assert {200, %{count: count}} = query(ctx.conn, [:people, :get_assignments_count], %{})
      assert count == 0
    end
  end

  describe "get_assignments_count milestones" do
    setup ctx, do: set_up(ctx)

    test "includes milestones due to today and tomorrow", ctx do
      project = create_project(ctx, gen_future_date(3))

      create_milestone(project, %{
        status: :pending,
        timeframe: %{
          contextual_start_date: ContextualDate.create_day_date(gen_past_date(3)),
          contextual_end_date: ContextualDate.create_day_date(Date.utc_today())
        }
      })

      create_milestone(project, %{
        status: :pending,
        timeframe: %{
          contextual_start_date: ContextualDate.create_day_date(gen_past_date(3)),
          contextual_end_date: ContextualDate.create_day_date(gen_future_date(1))
        }
      })

      assert {200, %{count: count}} = query(ctx.conn, [:people, :get_assignments_count], %{})
      assert count == 2
    end

    test "doesn't include milestones ending after tomorrow", ctx do
      project = create_project(ctx, gen_future_date(3))

      create_milestone(project, %{
        status: :pending,
        timeframe: %{
          contextual_start_date: ContextualDate.create_day_date(gen_past_date(3)),
          contextual_end_date: ContextualDate.create_day_date(gen_future_date(2))
        }
      })

      create_milestone(project, %{
        status: :pending,
        timeframe: %{
          contextual_start_date: ContextualDate.create_day_date(gen_past_date(3)),
          contextual_end_date: ContextualDate.create_day_date(gen_future_date(3))
        }
      })

      assert {200, %{count: count}} = query(ctx.conn, [:people, :get_assignments_count], %{})
      assert count == 0
    end

    test "doesn't include milestones that are done", ctx do
      project = create_project(ctx, gen_future_date(3))

      create_milestone(project, %{
        status: :done,
        timeframe: %{
          contextual_start_date: ContextualDate.create_day_date(gen_past_date(3)),
          contextual_end_date: ContextualDate.create_day_date(Date.utc_today())
        }
      })

      assert {200, %{count: count}} = query(ctx.conn, [:people, :get_assignments_count], %{})
      assert count == 0
    end
  end

  # --- Helpers ---

  defp tomorrow_date, do: DateTime.add(DateTime.utc_now(), 1, :day)
  defp gen_future_date(days), do: DateTime.add(DateTime.utc_now(), days, :day)
  defp gen_past_date(days), do: DateTime.add(DateTime.utc_now(), -days, :day)

  defp set_up(ctx) do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_space_member(:person, :space)
    |> Factory.add_space_member(:another_person, :space)
    |> Factory.log_in_person(:person)
  end

  defp create_project(ctx, date, attrs \\ %{}) do
    {:ok, project} =
      Operately.ProjectsFixtures.project_fixture(
        Map.merge(
          %{
            creator_id: ctx.person.id,
            company_id: ctx.company.id,
            group_id: ctx.company.company_space_id
          },
          attrs
        )
      )
      |> Project.changeset(%{next_check_in_scheduled_at: date})
      |> Repo.update()

    project
  end

  defp close_project(project) do
    {:ok, project} =
      Project.changeset(project, %{
        status: "closed",
        closed_at: DateTime.utc_now(),
        closed_by_id: project.creator_id
      })
      |> Repo.update()

    project
  end

  defp create_goal(person, company, date, attrs \\ %{}) do
    {:ok, goal} =
      Operately.GoalsFixtures.goal_fixture(person, Map.merge(%{space_id: company.company_space_id}, attrs))
      |> Goal.changeset(%{next_update_scheduled_at: date})
      |> Repo.update()

    goal
  end

  defp create_check_in(project, attrs \\ %{}) do
    project = Repo.preload(project, :champion)
    attrs = Enum.into(attrs, %{})

    Operately.ProjectsFixtures.check_in_fixture(
      %{
        author_id: project.champion.id,
        project_id: project.id
      }
      |> Map.merge(attrs)
    )
  end

  defp create_update(creator, goal, attrs \\ []) do
    Operately.GoalsFixtures.goal_update_fixture(creator, goal, attrs)
  end

  defp create_task(project, person, attrs) do
    task =
      Map.merge(%{project_id: project.id, creator_id: person.id}, attrs)
      |> Operately.TasksFixtures.task_fixture()

    Operately.TasksFixtures.assignee_fixture(%{
      task_id: task.id,
      person_id: person.id
    })

    Repo.preload(task, :project)
  end

  defp create_milestone(project, attrs) do
    Operately.ProjectsFixtures.milestone_fixture(Map.merge(%{project_id: project.id}, attrs))
  end

  defp acknowledge_check_in(check_in, person) do
    {:ok, check_in} =
      CheckIn.changeset(check_in, %{
        acknowledged_by_id: person.id,
        acknowledged_at: DateTime.utc_now()
      })
      |> Repo.update()

    check_in
  end

  defp acknowledge_goal_update(update, person) do
    {:ok, update} =
      Update.changeset(update, %{
        acknowledged_by_id: person.id,
        acknowledged_at: DateTime.utc_now()
      })
      |> Repo.update()

    update
  end

  @tag :count_query_failure
  test "database queue failure reaches the HTTP error handler", ctx do
    ctx = ctx |> Factory.setup() |> Factory.log_in_person(:creator)
    error = %DBConnection.ConnectionError{reason: :queue_timeout, message: "private diagnostic"}

    with_mock Operately.Repo, [:passthrough],
      all: fn query ->
        if match?(%Ecto.Query{combinations: [_ | _]}, query), do: raise(error), else: :meck.passthrough([query])
      end do
      ExUnit.CaptureLog.capture_log(fn ->
        {503, _, body} =
          Phoenix.ConnTest.assert_error_sent(503, fn ->
            Phoenix.ConnTest.dispatch(ctx.conn, OperatelyWeb.Endpoint, :get, "/api/v2/people/get_assignments_count", %{})
          end)

        assert Jason.decode!(body)["code"] == "database_connection_queue_timeout"
      end)
    end
  end

  @tag :count_query_failure
  test "unrelated count failure reaches the HTTP error handler", ctx do
    ctx = ctx |> Factory.setup() |> Factory.log_in_person(:creator)
    error = %RuntimeError{message: "private diagnostic"}

    with_mock Operately.Repo, [:passthrough],
      all: fn query ->
        if match?(%Ecto.Query{combinations: [_ | _]}, query), do: raise(error), else: :meck.passthrough([query])
      end do
      ExUnit.CaptureLog.capture_log(fn ->
        conn = Phoenix.ConnTest.dispatch(ctx.conn, OperatelyWeb.Endpoint, :get, "/api/v2/people/get_assignments_count", %{})
        assert conn.status == 500
        refute Map.has_key?(Jason.decode!(conn.resp_body), "code")
      end)
    end
  end
end
