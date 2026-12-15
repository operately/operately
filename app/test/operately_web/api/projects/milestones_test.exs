defmodule OperatelyWeb.Api.Projects.MilestonesTest do
  use OperatelyWeb.TurboCase
  use Operately.Support.Notifications

  alias Operately.Support.RichText
  alias Operately.Access.Binding

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:engineering)
    |> Factory.add_project(:project, :engineering)
    |> Factory.add_project_milestone(:milestone, :project)
    |> Factory.add_space_member(:space_member, :engineering)
  end

  describe "list tasks" do
    setup ctx do
      ctx
      |> Factory.add_project_task(:task1, :milestone)
      |> Factory.add_project_task(:task2, :milestone)
      |> Factory.add_project_task(:task3, :milestone)
      |> Factory.add_company_member(:assignee_person)
      |> Factory.add_task_assignee(:assignee, :task3, :assignee_person)
    end

    test "it requires authentication", ctx do
      assert {401, _} = query(ctx.conn, [:projects, :list_milestone_tasks], %{})
    end

    test "it requires a milestone_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = query(ctx.conn, [:projects, :list_milestone_tasks], %{})
      assert res.message == "Missing required fields: milestone_id"
    end

    test "it returns not found for non-existent milestone", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {404, _} = query(ctx.conn, [:projects, :list_milestone_tasks], %{
        milestone_id: Ecto.UUID.generate()
      })
    end

    test "it returns 404 for non-space-members", ctx do
      ctx =
        ctx
        |> Factory.edit_project_company_members_access(:project, :no_access)
        |> Factory.add_company_member(:member)
        |> Factory.log_in_person(:member)

      assert {404, _} = query(ctx.conn, [:projects, :list_milestone_tasks], %{
        milestone_id: Paths.milestone_id(ctx.milestone)
      })
    end

    test "it returns 404 for space members without view permission", ctx do
      ctx =
        ctx
        |> Factory.edit_project_company_members_access(:project, :no_access)
        |> Factory.edit_project_space_members_access(:project, :no_access)
        |> Factory.log_in_person(:space_member)

      assert {404, _} = query(ctx.conn, [:projects, :list_milestone_tasks], %{
        milestone_id: Paths.milestone_id(ctx.milestone)
      })
    end

    test "it returns tasks for project creator", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = query(ctx.conn, [:projects, :list_milestone_tasks], %{
        milestone_id: Paths.milestone_id(ctx.milestone)
      })

      assert length(res.tasks) == 3
      task_ids = Enum.map(res.tasks, & &1.id)
      assert Paths.task_id(ctx.task1) in task_ids
      assert Paths.task_id(ctx.task2) in task_ids
      assert Paths.task_id(ctx.task3) in task_ids

      # Verify task details are included
      task1 = Enum.find(res.tasks, &(&1.id == Paths.task_id(ctx.task1)))
      assert task1.name == ctx.task1.name
      assert task1.status.value == ctx.task1.task_status.value
      assert task1.milestone.id == Paths.milestone_id(ctx.milestone)
    end

    test "it lists tasks by creation time, with task ID breaking ties", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      [lower_id, higher_id, oldest] = Enum.sort_by([ctx.task1, ctx.task2, ctx.task3], & &1.id)

      for task <- [lower_id, higher_id] do
        task |> Ecto.Changeset.change(inserted_at: ~N[2026-01-02 09:00:00.000000]) |> Repo.update!()
      end

      oldest |> Ecto.Changeset.change(inserted_at: ~N[2026-01-01 09:00:00.000000]) |> Repo.update!()
      {:ok, _} = Operately.Projects.update_milestone(ctx.milestone, %{tasks_ordering_state: [Paths.task_id(higher_id)]})

      assert {200, %{tasks: tasks}} = query(ctx.conn, [:projects, :list_milestone_tasks], %{milestone_id: Paths.milestone_id(ctx.milestone)})
      assert Enum.map(tasks, & &1.id) == Enum.map([oldest, lower_id, higher_id], &Paths.task_id/1)
      assert Enum.all?(tasks, &(&1.milestone.tasks_ordering_state == [Paths.task_id(higher_id)]))
    end

    test "it returns tasks for space members with view access", ctx do
      ctx =
        ctx
        |> Factory.edit_project_company_members_access(:project, :no_access)
        |> Factory.edit_project_space_members_access(:project, :view_access)
        |> Factory.log_in_person(:space_member)

      assert {200, res} = query(ctx.conn, [:projects, :list_milestone_tasks], %{
        milestone_id: Paths.milestone_id(ctx.milestone)
      })

      assert length(res.tasks) == 3
    end

    test "it returns tasks for project champion", ctx do
      ctx =
        ctx
        |> Factory.add_project_contributor(:champion, :project, role: :champion)
        |> Factory.preload(:champion, :person)

      ctx = log_in_account(ctx, ctx.champion.person)

      assert {200, res} = query(ctx.conn, [:projects, :list_milestone_tasks], %{
        milestone_id: Paths.milestone_id(ctx.milestone)
      })

      assert length(res.tasks) == 3
    end

    test "it returns tasks for project reviewer", ctx do
      ctx =
        ctx
        |> Factory.add_project_contributor(:reviewer, :project, role: :reviewer)
        |> Factory.preload(:reviewer, :person)

      ctx = log_in_account(ctx, ctx.reviewer.person)

      assert {200, res} = query(ctx.conn, [:projects, :list_milestone_tasks], %{
        milestone_id: Paths.milestone_id(ctx.milestone)
      })

      assert length(res.tasks) == 3
    end

    test "it includes assigned people in task details", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = query(ctx.conn, [:projects, :list_milestone_tasks], %{
        milestone_id: Paths.milestone_id(ctx.milestone)
      })

      # Find the task with assignee
      assigned_task = Enum.find(res.tasks, &(&1.id == Paths.task_id(ctx.task3)))

      assert length(assigned_task.assignees) == 1
      assert hd(assigned_task.assignees).id == Paths.person_id(ctx.assignee_person)
    end

    test "it returns empty list for milestone with no tasks", ctx do
      ctx =
        ctx
        |> Factory.add_project_milestone(:empty_milestone, :project)
        |> Factory.log_in_person(:creator)

      assert {200, res} = query(ctx.conn, [:projects, :list_milestone_tasks], %{
        milestone_id: Paths.milestone_id(ctx.empty_milestone)
      })

      assert res.tasks == []
    end

    test "it only returns tasks for the specified milestone", ctx do
      ctx =
        ctx
        |> Factory.add_project_milestone(:other_milestone, :project)
        |> Factory.add_project_task(:other_task, :other_milestone)
        |> Factory.log_in_person(:creator)

      assert {200, res} = query(ctx.conn, [:projects, :list_milestone_tasks], %{
        milestone_id: Paths.milestone_id(ctx.milestone)
      })

      # Should only return tasks from the first milestone, not the other one
      assert length(res.tasks) == 3
      task_ids = Enum.map(res.tasks, & &1.id)
      assert Paths.task_id(ctx.other_task) not in task_ids
    end

    test "it works with milestones from different projects", ctx do
      ctx =
        ctx
        |> Factory.add_project(:other_project, :engineering)
        |> Factory.add_project_milestone(:other_milestone, :other_project)
        |> Factory.add_project_task(:other_task, :other_milestone)
        |> Factory.log_in_person(:creator)

      # Query tasks from first milestone
      assert {200, res1} = query(ctx.conn, [:projects, :list_milestone_tasks], %{
        milestone_id: Paths.milestone_id(ctx.milestone)
      })

      # Query tasks from second milestone
      assert {200, res2} = query(ctx.conn, [:projects, :list_milestone_tasks], %{
        milestone_id: Paths.milestone_id(ctx.other_milestone)
      })

      assert length(res1.tasks) == 3
      assert length(res2.tasks) == 1
      assert hd(res2.tasks).id == Paths.task_id(ctx.other_task)
    end

    test "it includes milestone information in task details", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = query(ctx.conn, [:projects, :list_milestone_tasks], %{
        milestone_id: Paths.milestone_id(ctx.milestone)
      })

      task = hd(res.tasks)
      assert task.milestone != nil
      assert task.milestone.id == Paths.milestone_id(ctx.milestone)
      assert task.milestone.title == ctx.milestone.title
    end

    test "it includes comments_count for tasks", ctx do
      ctx =
        ctx
        |> Factory.preload(:task1, :project)
        |> Factory.add_comment(:comment1, :task1)
        |> Factory.add_comment(:comment2, :task1)
        |> Factory.log_in_person(:creator)

      assert {200, res} = query(ctx.conn, [:projects, :list_milestone_tasks], %{
        milestone_id: Paths.milestone_id(ctx.milestone)
      })

      task_with_comments = Enum.find(res.tasks, &(&1.id == Paths.task_id(ctx.task1)))
      task_without_comments = Enum.find(res.tasks, &(&1.id == Paths.task_id(ctx.task2)))

      assert task_with_comments.comments_count == 2
      assert task_without_comments.comments_count == 0
    end
  end

  describe "update kanban" do
    setup ctx do
      ctx
      |> Factory.add_project_task(:task, :milestone)
    end

    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:projects, :update_milestone_kanban], %{})
    end

    test "it updates status and kanban state for a milestone", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      status_input =
        Enum.find(Operately.Projects.Project.task_statuses(ctx.project) || [], fn s -> s.value == "in_progress" end)
        |> then(fn status ->
          status
          |> Map.from_struct()
          |> Map.put(:color, to_string(status.color))
        end)

      kanban_state = %{
        pending: [],
        in_progress: [Paths.task_id(ctx.task)],
        done: [],
        canceled: []
      }

      assert {200, res} = mutation(ctx.conn, [:projects, :update_milestone_kanban], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        task_id: Paths.task_id(ctx.task),
        status: status_input,
        kanban_state: Jason.encode!(kanban_state)
      })

      assert res.task.status.value == "in_progress"

      milestone = Repo.reload(ctx.milestone)
      assert milestone.tasks_kanban_state["in_progress"] == kanban_state.in_progress
    end

    test "it rejects invalid statuses in kanban state", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      status_input =
        Enum.find(Operately.Projects.Project.task_statuses(ctx.project) || [], fn s -> s.value == "in_progress" end)
        |> then(fn status ->
          status
          |> Map.from_struct()
          |> Map.put(:color, to_string(status.color))
        end)

      invalid_kanban_state = %{
        pending: [],
        in_progress: [Paths.task_id(ctx.task)],
        done: [],
        canceled: [],
        blocked: [Paths.task_id(ctx.task)]
      }

      assert {400, res} = mutation(ctx.conn, [:projects, :update_milestone_kanban], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        task_id: Paths.task_id(ctx.task),
        status: status_input,
        kanban_state: Jason.encode!(invalid_kanban_state)
      })

      assert res.message == "Invalid status blocked"
    end

    test "it updates milestone tasks_kanban_state and only creates activity when task status changes", ctx do
      ctx =
        ctx
        |> Factory.add_project_task(:task, :milestone)
        |> Factory.log_in_person(:creator)

      status_input =
        Enum.find(Operately.Projects.Project.task_statuses(ctx.project) || [], fn s -> s.value == "in_progress" end)
        |> then(fn status ->
          status
          |> Map.from_struct()
          |> Map.put(:color, to_string(status.color))
        end)

      kanban_state = %{
        pending: [],
        in_progress: [Paths.task_id(ctx.task)],
        done: [],
        canceled: []
      }

      before_count = count_task_activities(ctx.task, "task_status_updating")

      assert {200, res1} = mutation(ctx.conn, [:projects, :update_milestone_kanban], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        task_id: Paths.task_id(ctx.task),
        status: status_input,
        kanban_state: Jason.encode!(kanban_state)
      })

      assert res1.task.id == Paths.task_id(ctx.task)

      milestone = Repo.reload(ctx.milestone)
      assert milestone.tasks_kanban_state["in_progress"] == kanban_state.in_progress
      assert count_task_activities(ctx.task, "task_status_updating") == before_count + 1

      assert {200, _res2} = mutation(ctx.conn, [:projects, :update_milestone_kanban], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        task_id: Paths.task_id(ctx.task),
        status: status_input,
        kanban_state: Jason.encode!(kanban_state)
      })

      assert count_task_activities(ctx.task, "task_status_updating") == before_count + 1
    end

    test "it doesn't create an activity when only the order changes", ctx do
      ctx =
        ctx
        |> Factory.add_project_task(:task1, :milestone)
        |> Factory.add_project_task(:task2, :milestone)
        |> Factory.log_in_person(:creator)

      status_input =
        Enum.find(Operately.Projects.Project.task_statuses(ctx.project) || [], fn s -> s.value == "in_progress" end)
        |> then(fn status ->
          status
          |> Map.from_struct()
          |> Map.put(:color, to_string(status.color))
        end)

      kanban_state_1 = %{
        pending: [],
        in_progress: [Paths.task_id(ctx.task1), Paths.task_id(ctx.task2)],
        done: [],
        canceled: []
      }

      kanban_state_2 = %{
        pending: [],
        in_progress: [Paths.task_id(ctx.task2), Paths.task_id(ctx.task1)],
        done: [],
        canceled: []
      }

      before_count = count_task_activities(ctx.task1, "task_status_updating")

      assert {200, _} = mutation(ctx.conn, [:projects, :update_milestone_kanban], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        task_id: Paths.task_id(ctx.task1),
        status: status_input,
        kanban_state: Jason.encode!(kanban_state_1)
      })

      assert count_task_activities(ctx.task1, "task_status_updating") == before_count + 1

      assert {200, _} = mutation(ctx.conn, [:projects, :update_milestone_kanban], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        task_id: Paths.task_id(ctx.task1),
        status: status_input,
        kanban_state: Jason.encode!(kanban_state_2)
      })

      milestone = Repo.reload(ctx.milestone)
      assert milestone.tasks_kanban_state["in_progress"] == kanban_state_2.in_progress
      assert count_task_activities(ctx.task1, "task_status_updating") == before_count + 1
    end

    test "it doesn't work when the task doesn't belong to the milestone project", ctx do
      ctx =
        ctx
        |> Factory.add_project(:project2, :engineering)
        |> Factory.add_project_milestone(:milestone2, :project2)
        |> Factory.add_project_task(:foreign_task, :milestone2)
        |> Factory.add_project_task(:task, :milestone)
        |> Factory.log_in_person(:creator)

      status_input =
        Enum.find(Operately.Projects.Project.task_statuses(ctx.project) || [], fn s -> s.value == "in_progress" end)
        |> then(fn status ->
          status
          |> Map.from_struct()
          |> Map.put(:color, to_string(status.color))
        end)

      kanban_state = %{
        pending: [],
        in_progress: [Paths.task_id(ctx.foreign_task)],
        done: [],
        canceled: []
      }

      assert {404, _} = mutation(ctx.conn, [:projects, :update_milestone_kanban], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        task_id: Paths.task_id(ctx.foreign_task),
        status: status_input,
        kanban_state: Jason.encode!(kanban_state)
      })
    end
  end

  describe "update title" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:projects, :update_milestone_title], %{})
    end

    test "it requires a milestone_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:projects, :update_milestone_title], %{title: "New Title"})
      assert res.message == "Missing required fields: milestone_id"
    end

    test "it requires a title", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:projects, :update_milestone_title], %{milestone_id: Paths.milestone_id(ctx.milestone)})
      assert res.message == "Missing required fields: title"
    end

    test "it returns not found for non-existent milestone", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {404, _} = mutation(ctx.conn, [:projects, :update_milestone_title], %{
        milestone_id: Ecto.UUID.generate(),
        title: "New Title"
      })
    end

    test "it returns forbidden for non-space-members", ctx do
      ctx =
        ctx
        |> Factory.edit_project_company_members_access(:project, :view_access)
        |> Factory.add_company_member(:member)
        |> Factory.log_in_person(:member)

      assert {403, _} = mutation(ctx.conn, [:projects, :update_milestone_title], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        title: "New Title"
      })
    end

    test "it returns forbidden for space members without edit permission", ctx do
      ctx =
        ctx
        |> Factory.edit_project_company_members_access(:project, :no_access)
        |> Factory.edit_project_space_members_access(:project, :view_access)
        |> Factory.log_in_person(:space_member)

      assert {403, _} = mutation(ctx.conn, [:projects, :update_milestone_title], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        title: "New Title"
      })
    end

    test "it updates the milestone title for project creator", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      original_title = ctx.milestone.title

      assert {200, res} = mutation(ctx.conn, [:projects, :update_milestone_title], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        title: "Updated Milestone Title"
      })
      updated_milestone = Repo.reload(ctx.milestone)

      assert res.milestone.title == "Updated Milestone Title"
      assert res.milestone.id == Paths.milestone_id(updated_milestone)

      assert updated_milestone.title == "Updated Milestone Title"
      assert updated_milestone.title != original_title
    end

    test "it updates the milestone title for space members with full access", ctx do
      ctx =
        ctx
        |> Factory.edit_project_company_members_access(:project, :no_access)
        |> Factory.edit_project_space_members_access(:project, :full_access)
        |> Factory.log_in_person(:space_member)

      assert {200, res} = mutation(ctx.conn, [:projects, :update_milestone_title], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        title: "Updated by Space Member"
      })

      assert res.milestone.title == "Updated by Space Member"

      updated_milestone = Repo.reload(ctx.milestone)
      assert updated_milestone.title == "Updated by Space Member"
    end

    test "it updates the milestone title for project champion", ctx do
      ctx =
        ctx
        |> Factory.add_project_contributor(:champion, :project, role: :champion, permissions: :full_access)
        |> Factory.preload(:champion, :person)

      ctx = log_in_account(ctx, ctx.champion.person)

      assert {200, res} = mutation(ctx.conn, [:projects, :update_milestone_title], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        title: "Updated by Champion"
      })

      assert res.milestone.title == "Updated by Champion"

      updated_milestone = Repo.reload(ctx.milestone)
      assert updated_milestone.title == "Updated by Champion"
    end

    test "it updates the milestone title for project reviewer", ctx do
      ctx =
        ctx
        |> Factory.add_project_contributor(:reviewer, :project, role: :reviewer, permissions: :full_access)
        |> Factory.preload(:reviewer, :person)

      ctx = log_in_account(ctx, ctx.reviewer.person)

      assert {200, res} = mutation(ctx.conn, [:projects, :update_milestone_title], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        title: "Updated by Reviewer"
      })

      assert res.milestone.title == "Updated by Reviewer"

      updated_milestone = Repo.reload(ctx.milestone)
      assert updated_milestone.title == "Updated by Reviewer"
    end

    test "it preserves other milestone fields when updating title", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      original_status = ctx.milestone.status
      original_timeframe = ctx.milestone.timeframe
      original_project_id = ctx.milestone.project_id

      assert {200, _res} = mutation(ctx.conn, [:projects, :update_milestone_title], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        title: "New Title Only"
      })

      updated_milestone = Repo.reload(ctx.milestone)
      assert updated_milestone.title == "New Title Only"
      assert updated_milestone.status == original_status
      assert updated_milestone.timeframe == original_timeframe
      assert updated_milestone.project_id == original_project_id
    end

    test "it validates title is not empty", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:projects, :update_milestone_title], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        title: ""
      })

      assert res.message == "Title cannot be empty"
    end

    test "it creates an activity when title is updated", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      before_count = count_activities(ctx.milestone.id, "milestone_title_updating")

      assert {200, _} = mutation(ctx.conn, [:projects, :update_milestone_title], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        title: "Activity Test Title"
      })

      after_count = count_activities(ctx.milestone.id, "milestone_title_updating")
      assert after_count == before_count + 1

      activity = get_activity(ctx.milestone.id, "milestone_title_updating")
      assert activity.content["milestone_id"] == ctx.milestone.id
      assert activity.content["project_id"] == ctx.project.id
      assert activity.content["company_id"] == ctx.project.company_id
      assert activity.content["space_id"] == ctx.project.group_id
      assert activity.content["old_title"] == ctx.milestone.title
      assert activity.content["new_title"] == "Activity Test Title"
    end

    test "it handles special characters in title", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      special_title = "Release v2.0 🚀 - Q1 2024 (Critical)"

      assert {200, res} = mutation(ctx.conn, [:projects, :update_milestone_title], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        title: special_title
      })

      assert res.milestone.title == special_title

      updated_milestone = Repo.reload(ctx.milestone)
      assert updated_milestone.title == special_title
    end

    test "it handles long titles", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      long_title = String.duplicate("A", 255)

      assert {200, res} = mutation(ctx.conn, [:projects, :update_milestone_title], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        title: long_title
      })

      assert res.milestone.title == long_title

      updated_milestone = Repo.reload(ctx.milestone)
      assert updated_milestone.title == long_title
    end

    test "it works with milestones from different projects", ctx do
      ctx =
        ctx
        |> Factory.add_project(:other_project, :engineering)
        |> Factory.add_project_milestone(:other_milestone, :other_project)
        |> Factory.log_in_person(:creator)

      # Update milestone from first project
      assert {200, res1} = mutation(ctx.conn, [:projects, :update_milestone_title], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        title: "Project 1 Milestone"
      })

      # Update milestone from second project
      assert {200, res2} = mutation(ctx.conn, [:projects, :update_milestone_title], %{
        milestone_id: Paths.milestone_id(ctx.other_milestone),
        title: "Project 2 Milestone"
      })

      assert res1.milestone.title == "Project 1 Milestone"
      assert res2.milestone.title == "Project 2 Milestone"

      # Verify both milestones were updated correctly
      updated_milestone1 = Repo.reload(ctx.milestone)
      updated_milestone2 = Repo.reload(ctx.other_milestone)

      assert updated_milestone1.title == "Project 1 Milestone"
      assert updated_milestone2.title == "Project 2 Milestone"
    end
  end

  describe "update due date" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:projects, :update_milestone_due_date], %{})
    end

    test "it requires a milestone_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:projects, :update_milestone_due_date], %{due_date: %{date: "2026-01-01", date_type: "day"}})
      assert res.message == "Missing required fields: milestone_id"
    end

    test "it returns not found for non-existent milestone", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {404, _} = mutation(ctx.conn, [:projects, :update_milestone_due_date], %{
        milestone_id: Ecto.UUID.generate(),
        due_date: %{date: "2026-01-01", date_type: "day"}
      })
    end

    test "it returns forbidden for non-space-members", ctx do
      ctx =
        ctx
        |> Factory.edit_project_company_members_access(:project, :view_access)
        |> Factory.add_company_member(:member)
        |> Factory.log_in_person(:member)

      assert {403, _} = mutation(ctx.conn, [:projects, :update_milestone_due_date], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        due_date: %{date: "2026-01-01", date_type: "day"}
      })
    end

    test "it returns forbidden for space members without edit permission", ctx do
      ctx =
        ctx
        |> Factory.edit_project_company_members_access(:project, :no_access)
        |> Factory.edit_project_space_members_access(:project, :view_access)
        |> Factory.log_in_person(:space_member)

      assert {403, _} = mutation(ctx.conn, [:projects, :update_milestone_due_date], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        due_date: %{date: "2026-01-01", date_type: "day"}
      })
    end

    test "it updates the milestone due date for project creator", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      contextual_date = %{
        date: "2026-01-01",
        date_type: "day",
        value: "Jan 1, 2026"
      }

      assert {200, res} = mutation(ctx.conn, [:projects, :update_milestone_due_date], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        due_date: contextual_date
      })

      assert res.milestone.id == Paths.milestone_id(ctx.milestone)
      assert res.milestone.timeframe.contextual_end_date == with_typename(contextual_date, "contextual_date")

      updated_milestone = Repo.reload(ctx.milestone)
      assert Operately.ContextualDates.Timeframe.end_date(updated_milestone.timeframe) == ~D[2026-01-01]
    end

    test "it can set due date to nil", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = mutation(ctx.conn, [:projects, :update_milestone_due_date], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        due_date: nil
      })

      assert res.milestone.id == Paths.milestone_id(ctx.milestone)

      updated_milestone = Repo.reload(ctx.milestone)
      assert updated_milestone.timeframe == nil || updated_milestone.timeframe.contextual_end_date == nil
    end

    test "it preserves start date when updating due date", ctx do
      # First set a timeframe with both start and end dates
      {:ok, milestone_with_timeframe} = Operately.Projects.update_milestone(ctx.milestone, %{
        timeframe: %{
          contextual_start_date: %{date: "2025-12-01", date_type: "day", value: "Dec 1, 2025"},
          contextual_end_date: %{date: "2025-12-31", date_type: "day", value: "Dec 31, 2025"}
        }
      })

      ctx = %{ctx | milestone: milestone_with_timeframe}
      ctx = Factory.log_in_person(ctx, :creator)

      new_due_date = %{
        date: "2026-03-15",
        date_type: "day",
        value: "Mar 15, 2026"
      }

      assert {200, _} = mutation(ctx.conn, [:projects, :update_milestone_due_date], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        due_date: new_due_date
      })

      updated_milestone = Repo.reload(ctx.milestone)
      assert Operately.ContextualDates.Timeframe.start_date(updated_milestone.timeframe) == ~D[2025-12-01]
      assert Operately.ContextualDates.Timeframe.end_date(updated_milestone.timeframe) == ~D[2026-03-15]
    end

    test "it creates timeframe when milestone has none", ctx do
      # Ensure milestone has no timeframe
      {:ok, milestone_no_timeframe} = Operately.Projects.update_milestone(ctx.milestone, %{timeframe: nil})
      ctx = %{ctx | milestone: milestone_no_timeframe}
      ctx = Factory.log_in_person(ctx, :creator)

      contextual_date = %{
        date: "2026-06-01",
        date_type: "day",
        value: "Jun 1, 2026"
      }

      assert {200, _} = mutation(ctx.conn, [:projects, :update_milestone_due_date], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        due_date: contextual_date
      })

      updated_milestone = Repo.reload(ctx.milestone)
      assert updated_milestone.timeframe != nil
      assert Operately.ContextualDates.Timeframe.start_date(updated_milestone.timeframe) == nil
      assert Operately.ContextualDates.Timeframe.end_date(updated_milestone.timeframe) == ~D[2026-06-01]
    end

    test "it updates due date for space members with full access", ctx do
      ctx =
        ctx
        |> Factory.edit_project_company_members_access(:project, :no_access)
        |> Factory.edit_project_space_members_access(:project, :full_access)
        |> Factory.log_in_person(:space_member)

      contextual_date = %{
        date: "2026-02-14",
        date_type: "day",
        value: "Feb 14, 2026"
      }

      assert {200, _} = mutation(ctx.conn, [:projects, :update_milestone_due_date], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        due_date: contextual_date
      })

      updated_milestone = Repo.reload(ctx.milestone)
      assert Operately.ContextualDates.Timeframe.end_date(updated_milestone.timeframe) == ~D[2026-02-14]
    end

    test "it creates an activity when due date is updated", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      before_count = count_activities(ctx.milestone.id, "milestone_due_date_updating")

      contextual_date = %{
        "date" => "2026-04-01",
        "date_type" => "day",
        "value" => "Apr 1, 2026"
      }

      assert {200, _} = mutation(ctx.conn, [:projects, :update_milestone_due_date], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        due_date: contextual_date
      })

      after_count = count_activities(ctx.milestone.id, "milestone_due_date_updating")
      assert after_count == before_count + 1

      activity = get_activity(ctx.milestone.id, "milestone_due_date_updating")
      assert activity.content["milestone_id"] == ctx.milestone.id
      assert activity.content["project_id"] == ctx.project.id
      assert activity.content["company_id"] == ctx.project.company_id
      assert activity.content["space_id"] == ctx.project.group_id
      assert activity.content["new_due_date"] == contextual_date
    end

    test "it handles different date types", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      quarter_date = %{
        date: "2026-06-01",
        date_type: "quarter",
        value: "Q2 2026"
      }

      assert {200, res} = mutation(ctx.conn, [:projects, :update_milestone_due_date], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        due_date: quarter_date
      })

      assert res.milestone.timeframe.contextual_end_date == with_typename(quarter_date, "contextual_date")
    end

    test "it works with milestones from different projects", ctx do
      ctx =
        ctx
        |> Factory.add_project(:other_project, :engineering)
        |> Factory.add_project_milestone(:other_milestone, :other_project)
        |> Factory.log_in_person(:creator)

      date1 = %{date: "2026-01-15", date_type: "day", value: "Jan 15, 2026"}
      date2 = %{date: "2026-02-15", date_type: "day", value: "Feb 15, 2026"}

      # Update milestone from first project
      assert {200, _} = mutation(ctx.conn, [:projects, :update_milestone_due_date], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        due_date: date1
      })

      # Update milestone from second project
      assert {200, _} = mutation(ctx.conn, [:projects, :update_milestone_due_date], %{
        milestone_id: Paths.milestone_id(ctx.other_milestone),
        due_date: date2
      })

      # Verify both milestones were updated correctly
      updated_milestone1 = Repo.reload(ctx.milestone)
      updated_milestone2 = Repo.reload(ctx.other_milestone)

      assert Operately.ContextualDates.Timeframe.end_date(updated_milestone1.timeframe) == ~D[2026-01-15]
      assert Operately.ContextualDates.Timeframe.end_date(updated_milestone2.timeframe) == ~D[2026-02-15]
    end

    #
    # Notifications
    #

    test "it sends notifications to subscribed people", ctx do
      use Operately.Support.Notifications

      ctx =
        ctx
        |> Factory.add_space_member(:subscriber, :engineering)
        |> Factory.log_in_person(:creator)

      # Subscribe the person to the milestone
      {:ok, _} = Operately.Notifications.create_subscription(%{
        subscription_list_id: ctx.milestone.subscription_list_id,
        person_id: ctx.subscriber.id,
        type: :joined
      })

      due_date = %{date: "2026-03-15", date_type: "day", value: "Mar 15, 2026"}

      {200, _} = Oban.Testing.with_testing_mode(:manual, fn ->
        mutation(ctx.conn, [:projects, :update_milestone_due_date], %{
          milestone_id: Paths.milestone_id(ctx.milestone),
          due_date: due_date
        })
      end)

      action = "milestone_due_date_updating"
      activity = get_activity(milestone: ctx.milestone, action: action)

      assert 0 == notifications_count(action: action)

      dispatch_activity_notifications(activity.id)
      notifications = fetch_notifications(activity.id, action: action)

      assert 1 == notifications_count(action: action)
      assert hd(notifications).person_id == ctx.subscriber.id
    end

    test "it sends notifications to multiple subscribed people", ctx do
      use Operately.Support.Notifications

      ctx =
        ctx
        |> Factory.add_space_member(:subscriber1, :engineering)
        |> Factory.add_space_member(:subscriber2, :engineering)
        |> Factory.log_in_person(:creator)

      # Subscribe both people to the milestone
      {:ok, _} = Operately.Notifications.create_subscription(%{
        subscription_list_id: ctx.milestone.subscription_list_id,
        person_id: ctx.subscriber1.id,
        type: :joined
      })

      {:ok, _} = Operately.Notifications.create_subscription(%{
        subscription_list_id: ctx.milestone.subscription_list_id,
        person_id: ctx.subscriber2.id,
        type: :joined
      })

      due_date = %{date: "2026-04-20", date_type: "day", value: "Apr 20, 2026"}

      {200, _} = Oban.Testing.with_testing_mode(:manual, fn ->
        mutation(ctx.conn, [:projects, :update_milestone_due_date], %{
          milestone_id: Paths.milestone_id(ctx.milestone),
          due_date: due_date
        })
      end)

      action = "milestone_due_date_updating"
      activity = get_activity(milestone: ctx.milestone, action: action)

      assert 0 == notifications_count(action: action)

      dispatch_activity_notifications(activity.id)
      notifications = fetch_notifications(activity.id, action: action)

      assert 2 == notifications_count(action: action)

      [ctx.subscriber1, ctx.subscriber2]
      |> Enum.each(fn p ->
        assert Enum.find(notifications, &(&1.person_id == p.id))
      end)
    end

    test "it does not notify the author of the due date change", ctx do
      use Operately.Support.Notifications

      ctx = Factory.log_in_person(ctx, :creator)

      # Creator is already subscribed (milestone creator subscription)
      due_date = %{date: "2026-05-10", date_type: "day", value: "May 10, 2026"}

      {200, _} = Oban.Testing.with_testing_mode(:manual, fn ->
        mutation(ctx.conn, [:projects, :update_milestone_due_date], %{
          milestone_id: Paths.milestone_id(ctx.milestone),
          due_date: due_date
        })
      end)

      action = "milestone_due_date_updating"
      activity = get_activity(milestone: ctx.milestone, action: action)

      dispatch_activity_notifications(activity.id)

      # Creator should not receive notification even though they're subscribed
      assert notifications_count(action: action) == 0
    end

    test "Person without permissions is not notified even if subscribed", ctx do
      use Operately.Support.Notifications
      alias Operately.Access.Binding

      # Without permissions
      ctx =
        ctx
        |> Factory.log_in_person(:creator)
        |> Factory.add_company_member(:person)
        |> Factory.add_project(:project, :engineering, company_access_level: Binding.no_access())
        |> Factory.add_project_milestone(:milestone, :project)

      # Subscribe the person to the milestone
      {:ok, _} = Operately.Notifications.create_subscription(%{
        subscription_list_id: ctx.milestone.subscription_list_id,
        person_id: ctx.person.id,
        type: :joined
      })

      due_date = %{date: "2026-06-15", date_type: "day", value: "Jun 15, 2026"}

      {200, _} = Oban.Testing.with_testing_mode(:manual, fn ->
        mutation(ctx.conn, [:projects, :update_milestone_due_date], %{
          milestone_id: Paths.milestone_id(ctx.milestone),
          due_date: due_date
        })
      end)

      action = "milestone_due_date_updating"
      activity = get_activity(milestone: ctx.milestone, action: action)

      dispatch_activity_notifications(activity.id)

      assert notifications_count(action: action) == 0
      assert fetch_notifications(activity.id, action: action) == []

      # With permissions
      :timer.sleep(25)
      {:ok, _} = Operately.Groups.add_members(ctx.creator, ctx.engineering.id, [
        %{id: ctx.person.id, access_level: Operately.Access.Binding.view_access()}
      ])

      {200, _} = Oban.Testing.with_testing_mode(:manual, fn ->
        mutation(ctx.conn, [:projects, :update_milestone_due_date], %{
          milestone_id: Paths.milestone_id(ctx.milestone),
          due_date: %{date: "2026-07-20", date_type: "day", value: "Jul 20, 2026"}
        })
      end)

      activity = get_activity(milestone: ctx.milestone, action: action)

      dispatch_activity_notifications(activity.id)
      notifications = fetch_notifications(activity.id, action: action)

      assert notifications_count(action: action) == 1
      assert hd(notifications).person_id == ctx.person.id
    end
  end

  describe "update description" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:projects, :update_milestone_description], %{})
    end

    test "it requires a milestone_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:projects, :update_milestone_description], %{description: RichText.rich_text("Test description", :as_string)})
      assert res.message == "Missing required fields: milestone_id"
    end

    test "it requires a description", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:projects, :update_milestone_description], %{milestone_id: Paths.milestone_id(ctx.milestone)})
      assert res.message == "Missing required fields: description"
    end

    test "it returns not found for non-existent milestone", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {404, _} = mutation(ctx.conn, [:projects, :update_milestone_description], %{
        milestone_id: Ecto.UUID.generate(),
        description: RichText.rich_text("Test description", :as_string)
      })
    end

    test "it returns forbidden for non-space-members", ctx do
      ctx =
        ctx
        |> Factory.edit_project_company_members_access(:project, :view_access)
        |> Factory.add_company_member(:member)
        |> Factory.log_in_person(:member)

      assert {403, _} = mutation(ctx.conn, [:projects, :update_milestone_description], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        description: RichText.rich_text("Test description", :as_string)
      })
    end

    test "it returns forbidden for space members without edit permission", ctx do
      ctx =
        ctx
        |> Factory.edit_project_company_members_access(:project, :no_access)
        |> Factory.edit_project_space_members_access(:project, :view_access)
        |> Factory.log_in_person(:space_member)

      assert {403, _} = mutation(ctx.conn, [:projects, :update_milestone_description], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        description: RichText.rich_text("Test description", :as_string)
      })
    end

    test "Project creator can update milestone description", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      description = RichText.rich_text("Updated milestone description")

      assert {200, res} = mutation(ctx.conn, [:projects, :update_milestone_description], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        description: Jason.encode!(description)
      })

      assert res.milestone.description == Jason.encode!(description)
      assert res.milestone.id == Paths.milestone_id(ctx.milestone)

      updated_milestone = Repo.reload(ctx.milestone)
      assert updated_milestone.description == description
    end

    test "Space members with full access can update milestone description", ctx do
      ctx =
        ctx
        |> Factory.edit_project_company_members_access(:project, :no_access)
        |> Factory.edit_project_space_members_access(:project, :full_access)
        |> Factory.log_in_person(:space_member)

      description = RichText.rich_text("Updated by space member")

      assert {200, res} = mutation(ctx.conn, [:projects, :update_milestone_description], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        description: Jason.encode!(description)
      })

      assert res.milestone.description == Jason.encode!(description)

      updated_milestone = Repo.reload(ctx.milestone)
      assert updated_milestone.description == description
    end

    test "Project champion can update milestone description", ctx do
      ctx =
        ctx
        |> Factory.add_project_contributor(:champion, :project, role: :champion, permissions: :full_access)
        |> Factory.preload(:champion, :person)

      ctx = log_in_account(ctx, ctx.champion.person)

      description = RichText.rich_text("Updated by champion")

      assert {200, res} = mutation(ctx.conn, [:projects, :update_milestone_description], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        description: Jason.encode!(description)
      })

      assert res.milestone.description == Jason.encode!(description)

      updated_milestone = Repo.reload(ctx.milestone)
      assert updated_milestone.description == description
    end

    test "Project reviewer can update milestone description", ctx do
      ctx =
        ctx
        |> Factory.add_project_contributor(:reviewer, :project, role: :reviewer, permissions: :full_access)
        |> Factory.preload(:reviewer, :person)

      ctx = log_in_account(ctx, ctx.reviewer.person)

      description = RichText.rich_text("Updated by reviewer")

      assert {200, res} = mutation(ctx.conn, [:projects, :update_milestone_description], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        description: Jason.encode!(description)
      })

      assert res.milestone.description == Jason.encode!(description)

      updated_milestone = Repo.reload(ctx.milestone)
      assert updated_milestone.description == description
    end

    test "it preserves other milestone fields when updating description", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      original_title = ctx.milestone.title
      original_status = ctx.milestone.status
      original_timeframe = ctx.milestone.timeframe
      original_project_id = ctx.milestone.project_id

      description = RichText.rich_text("New description only")

      assert {200, _res} = mutation(ctx.conn, [:projects, :update_milestone_description], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        description: Jason.encode!(description)
      })

      updated_milestone = Repo.reload(ctx.milestone)
      assert updated_milestone.description == description
      assert updated_milestone.title == original_title
      assert updated_milestone.status == original_status
      assert updated_milestone.timeframe == original_timeframe
      assert updated_milestone.project_id == original_project_id
    end

    test "it can set description to empty", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      empty_description = RichText.rich_text("")

      assert {200, res} = mutation(ctx.conn, [:projects, :update_milestone_description], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        description: Jason.encode!(empty_description)
      })

      assert res.milestone.description == Jason.encode!(empty_description)

      updated_milestone = Repo.reload(ctx.milestone)
      assert updated_milestone.description == empty_description
    end

    #
    # Activity
    #

    test "it creates an activity when description is updated", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      before_count = count_activities(ctx.milestone.id, "milestone_description_updating")

      assert {200, _} = mutation(ctx.conn, [:projects, :update_milestone_description], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        description: RichText.rich_text("Activity test description", :as_string)
      })

      after_count = count_activities(ctx.milestone.id, "milestone_description_updating")
      assert after_count == before_count + 1

      activity = get_activity(ctx.milestone.id, "milestone_description_updating")
      assert activity.content["milestone_id"] == ctx.milestone.id
      assert activity.content["project_id"] == ctx.project.id
      assert activity.content["company_id"] == ctx.project.company_id
      assert activity.content["space_id"] == ctx.project.group_id
      assert activity.content["milestone_name"] == ctx.milestone.title
      assert activity.content["has_description"] == true
    end

    test "it tracks has_description correctly for empty descriptions", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, _} = mutation(ctx.conn, [:projects, :update_milestone_description], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        description: RichText.rich_text("", :as_string)
      })

      activity = get_activity(ctx.milestone.id, "milestone_description_updating")
      assert activity.content["has_description"] == false
    end

    #
    # Subscriptions
    #

    test "it creates subscriptions for mentioned people", ctx do
      ctx =
        ctx
        |> Factory.add_company_member(:mentioned_person)
        |> Factory.log_in_person(:creator)

      description = RichText.rich_text(mentioned_people: [ctx.mentioned_person])

      assert {200, _} = mutation(ctx.conn, [:projects, :update_milestone_description], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        description: description
      })

      milestone = Repo.reload(ctx.milestone)

      {:ok, subscription} =
        Operately.Notifications.Subscription.get(:system,
          subscription_list_id: milestone.subscription_list_id,
          person_id: ctx.mentioned_person.id
        )

      assert subscription.type == :mentioned
      refute subscription.canceled
    end

    test "it creates subscriptions for multiple mentioned people", ctx do
      ctx =
        ctx
        |> Factory.add_company_member(:person1)
        |> Factory.add_company_member(:person2)
        |> Factory.log_in_person(:creator)

      description = RichText.rich_text(mentioned_people: [ctx.person1, ctx.person2])

      assert {200, _} = mutation(ctx.conn, [:projects, :update_milestone_description], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        description: description
      })

      milestone = Repo.reload(ctx.milestone)

      {:ok, subscription1} =
        Operately.Notifications.Subscription.get(:system,
          subscription_list_id: milestone.subscription_list_id,
          person_id: ctx.person1.id
        )

      {:ok, subscription2} =
        Operately.Notifications.Subscription.get(:system,
          subscription_list_id: milestone.subscription_list_id,
          person_id: ctx.person2.id
        )

      assert subscription1.type == :mentioned
      assert subscription2.type == :mentioned
      refute subscription1.canceled
      refute subscription2.canceled
    end

    test "repeated plain description updates keep a single editor subscription", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      first_description = RichText.rich_text("First milestone description")
      second_description = RichText.rich_text("Second milestone description")

      assert {200, _} = mutation(ctx.conn, [:projects, :update_milestone_description], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        description: Jason.encode!(first_description)
      })

      assert {200, _} = mutation(ctx.conn, [:projects, :update_milestone_description], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        description: Jason.encode!(second_description)
      })

      milestone = Repo.reload(ctx.milestone)

      assert subscription_count(milestone.subscription_list_id, ctx.creator.id) == 1
    end

    test "repeated mention updates keep a single mentioned-person subscription", ctx do
      ctx =
        ctx
        |> Factory.add_company_member(:mentioned_person)
        |> Factory.log_in_person(:creator)

      description = RichText.rich_text(mentioned_people: [ctx.mentioned_person])

      assert {200, _} = mutation(ctx.conn, [:projects, :update_milestone_description], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        description: description
      })

      assert {200, _} = mutation(ctx.conn, [:projects, :update_milestone_description], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        description: description
      })

      milestone = Repo.reload(ctx.milestone)

      assert subscription_count(milestone.subscription_list_id, ctx.mentioned_person.id) == 1
    end

    #
    # Notifications
    #

    test "it sends notifications to mentioned people", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:mentioned_person, :engineering)
        |> Factory.log_in_person(:creator)

      description = RichText.rich_text(mentioned_people: [ctx.mentioned_person])

      {200, _} = Oban.Testing.with_testing_mode(:manual, fn ->
        mutation(ctx.conn, [:projects, :update_milestone_description], %{
          milestone_id: Paths.milestone_id(ctx.milestone),
          description: description
        })
      end)

      action = "milestone_description_updating"
      activity = get_activity(ctx.milestone.id, action)

      assert 0 == notifications_count(action: action)

      dispatch_activity_notifications(activity.id)
      notifications = fetch_notifications(activity.id, action: action)

      assert 1 == notifications_count(action: action)
      assert hd(notifications).person_id == ctx.mentioned_person.id
    end

    test "it sends notifications to multiple mentioned people", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:person1, :engineering)
        |> Factory.add_space_member(:person2, :engineering)
        |> Factory.log_in_person(:creator)

      description = RichText.rich_text(mentioned_people: [ctx.person1, ctx.person2])

      {200, _} = Oban.Testing.with_testing_mode(:manual, fn ->
        mutation(ctx.conn, [:projects, :update_milestone_description], %{
          milestone_id: Paths.milestone_id(ctx.milestone),
          description: description
        })
      end)

      action = "milestone_description_updating"
      activity = get_activity(ctx.milestone.id, action)

      assert 0 == notifications_count(action: action)

      dispatch_activity_notifications(activity.id)
      notifications = fetch_notifications(activity.id, action: action)

      assert 2 == notifications_count(action: action)

      [ctx.person1, ctx.person2]
      |> Enum.each(fn p ->
        assert Enum.find(notifications, &(&1.person_id == p.id))
      end)
    end

    test "it continues to notify subscribed people even when not mentioned", ctx do
      ctx = Factory.add_space_member(ctx, :mentioned_person, :engineering)
      ctx = Factory.log_in_person(ctx, :creator)

      # First update: mention the person
      description_with_mention = RichText.rich_text(mentioned_people: [ctx.mentioned_person])

      {200, _} = Oban.Testing.with_testing_mode(:manual, fn ->
        mutation(ctx.conn, [:projects, :update_milestone_description], %{
          milestone_id: Paths.milestone_id(ctx.milestone),
          description: description_with_mention
        })
      end)

      action = "milestone_description_updating"
      activity = get_activity(ctx.milestone.id, action)

      dispatch_activity_notifications(activity.id)
      notifications = fetch_notifications(activity.id, action: action)

      assert 1 == notifications_count(action: action)
      assert hd(notifications).person_id == ctx.mentioned_person.id

      # Second update: don't mention the person, but they should still be notified
      :timer.sleep(25)
      description_without_mention = RichText.rich_text("Updated description without mentions", :as_string)

      {200, _} = Oban.Testing.with_testing_mode(:manual, fn ->
        mutation(ctx.conn, [:projects, :update_milestone_description], %{
          milestone_id: Paths.milestone_id(ctx.milestone),
          description: description_without_mention
        })
      end)

      activity = get_activity(ctx.milestone.id, action)

      dispatch_activity_notifications(activity.id)
      notifications = fetch_notifications(activity.id, action: action)

      assert 2 == notifications_count(action: action)
      assert Enum.find(notifications, &(&1.person_id == ctx.mentioned_person.id))
    end

    test "Person without permissions is not notified when mentioned", ctx do
      # Without permissions
      ctx =
        ctx
        |> Factory.log_in_person(:creator)
        |> Factory.add_company_member(:person)
        |> Factory.add_project(:project, :engineering, company_access_level: Binding.no_access())
        |> Factory.add_project_milestone(:milestone, :project)

      description = RichText.rich_text(mentioned_people: [ctx.person])

      {200, _} = Oban.Testing.with_testing_mode(:manual, fn ->
        mutation(ctx.conn, [:projects, :update_milestone_description], %{
          milestone_id: Paths.milestone_id(ctx.milestone),
          description: description
        })
      end)

      action = "milestone_description_updating"
      activity = get_activity(ctx.milestone.id, action)

      dispatch_activity_notifications(activity.id)

      assert notifications_count(action: action) == 0
      assert fetch_notifications(activity.id, action: action) == []

      # With permissions
      :timer.sleep(25)
      {:ok, _} = Operately.Groups.add_members(ctx.creator, ctx.engineering.id, [
        %{id: ctx.person.id, access_level: Operately.Access.Binding.view_access()}
      ])

      {200, _} = Oban.Testing.with_testing_mode(:manual, fn ->
        mutation(ctx.conn, [:projects, :update_milestone_description], %{
          milestone_id: Paths.milestone_id(ctx.milestone),
          description: description
        })
      end)

      activity = get_activity(ctx.milestone.id, action)

      dispatch_activity_notifications(activity.id)
      notifications = fetch_notifications(activity.id, action: action)

      assert notifications_count(action: action) == 1
      assert hd(notifications).person_id == ctx.person.id
    end
  end

  describe "update ordering" do
    setup ctx do
      ctx
      |> Factory.add_project_milestone(:milestone2, :project)
      |> Factory.add_project_milestone(:milestone3, :project)
    end

    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:projects, :update_milestone_ordering], %{})
    end

    test "it requires a project_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:projects, :update_milestone_ordering], %{ordering_state: []})

      assert res.message == "Missing required fields: project_id"
    end

    test "it returns not found for non-existent project", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      fake_project = %Operately.Projects.Project{id: Ecto.UUID.generate(), name: "Missing"}

      assert {404, _} = mutation(ctx.conn, [:projects, :update_milestone_ordering], %{
        project_id: Paths.project_id(fake_project),
        ordering_state: []
      })
    end

    test "it returns forbidden for members without edit access", ctx do
      ctx =
        ctx
        |> Factory.edit_project_company_members_access(:project, :no_access)
        |> Factory.edit_project_space_members_access(:project, :view_access)
        |> Factory.log_in_person(:space_member)

      assert {403, _} = mutation(ctx.conn, [:projects, :update_milestone_ordering], %{
        project_id: Paths.project_id(ctx.project),
        ordering_state: []
      })
    end

    test "it rejects milestones from other projects", ctx do
      ctx =
        ctx
        |> Factory.add_project(:other_project, :engineering)
        |> Factory.add_project_milestone(:other_milestone, :other_project)
        |> Factory.log_in_person(:creator)

      assert {400, res} = mutation(ctx.conn, [:projects, :update_milestone_ordering], %{
        project_id: Paths.project_id(ctx.project),
        ordering_state: [
          Paths.milestone_id(ctx.milestone),
          Paths.milestone_id(ctx.other_milestone)
        ]
      })

      assert res.message == "Some milestone IDs do not belong to this project"
    end

    test "it appends missing milestone ids when saving", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      partial_state = [Paths.milestone_id(ctx.milestone3)]

      assert {200, res} = mutation(ctx.conn, [:projects, :update_milestone_ordering], %{
        project_id: Paths.project_id(ctx.project),
        ordering_state: partial_state
      })

      project_after = Repo.reload(ctx.project)

      expected_order = [
        Paths.milestone_id(ctx.milestone3),
        Paths.milestone_id(ctx.milestone),
        Paths.milestone_id(ctx.milestone2)
      ]

      assert project_after.milestones_ordering_state == expected_order
      assert res.project.milestones_ordering_state == expected_order
    end

    test "it reorders milestones and returns updated ordering", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      new_order = [
        Paths.milestone_id(ctx.milestone2),
        Paths.milestone_id(ctx.milestone3),
        Paths.milestone_id(ctx.milestone)
      ]

      assert {200, res} = mutation(ctx.conn, [:projects, :update_milestone_ordering], %{
        project_id: Paths.project_id(ctx.project),
        ordering_state: new_order
      })

      project_after = Repo.reload(ctx.project)

      assert project_after.milestones_ordering_state == new_order
      assert res.project.milestones_ordering_state == new_order
    end
  end

  describe "delete" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:projects, :delete_milestone], %{})
    end

    test "it requires a milestone_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:projects, :delete_milestone], %{})
      assert res.message == "Missing required fields: milestone_id"
    end

    test "it returns not found for non-existent milestone", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {404, _} = mutation(ctx.conn, [:projects, :delete_milestone], %{
        milestone_id: Ecto.UUID.generate()
      })
    end

    test "it returns forbidden for non-space-members", ctx do
      ctx =
        ctx
        |> Factory.edit_project_company_members_access(:project, :view_access)
        |> Factory.add_company_member(:member)
        |> Factory.log_in_person(:member)

      assert {403, _} = mutation(ctx.conn, [:projects, :delete_milestone], %{
        milestone_id: Paths.milestone_id(ctx.milestone)
      })
    end

    test "it returns forbidden for space members without edit access", ctx do
      ctx =
        ctx
        |> Factory.edit_project_company_members_access(:project, :no_access)
        |> Factory.edit_project_space_members_access(:project, :comment_access)
        |> Factory.log_in_person(:space_member)

      assert {403, _} = mutation(ctx.conn, [:projects, :delete_milestone], %{
        milestone_id: Paths.milestone_id(ctx.milestone)
      })
    end

    test "it deletes the milestone for project creator", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      milestone_id = ctx.milestone.id

      project_before = Repo.reload(ctx.project)
      assert project_before.milestones_ordering_state == [Paths.milestone_id(ctx.milestone)]

      assert {200, res} = mutation(ctx.conn, [:projects, :delete_milestone], %{
        milestone_id: Paths.milestone_id(ctx.milestone)
      })

      assert res.success == true

      # Verify milestone is deleted
      assert Repo.get(Operately.Projects.Milestone, milestone_id) == nil

      project_after = Repo.reload(project_before)
      assert project_after.milestones_ordering_state == []
    end

    test "it deletes the milestone for space members with full access", ctx do
      ctx =
        ctx
        |> Factory.edit_project_company_members_access(:project, :no_access)
        |> Factory.edit_project_space_members_access(:project, :full_access)
        |> Factory.log_in_person(:space_member)

      milestone_id = ctx.milestone.id

      assert {200, res} = mutation(ctx.conn, [:projects, :delete_milestone], %{
        milestone_id: Paths.milestone_id(ctx.milestone)
      })

      assert res.success == true

      # Verify milestone is deleted
      assert Repo.get(Operately.Projects.Milestone, milestone_id) == nil
    end

    test "it deletes the milestone for project champion", ctx do
      ctx =
        ctx
        |> Factory.add_project_contributor(:champion, :project, role: :champion, permissions: :full_access)
        |> Factory.preload(:champion, :person)

      ctx = log_in_account(ctx, ctx.champion.person)
      milestone_id = ctx.milestone.id

      assert {200, res} = mutation(ctx.conn, [:projects, :delete_milestone], %{
        milestone_id: Paths.milestone_id(ctx.milestone)
      })

      assert res.success == true

      # Verify milestone is deleted
      assert Repo.get(Operately.Projects.Milestone, milestone_id) == nil
    end

    test "it deletes the milestone for project reviewer", ctx do
      ctx =
        ctx
        |> Factory.add_project_contributor(:reviewer, :project, role: :reviewer, permissions: :full_access)
        |> Factory.preload(:reviewer, :person)

      ctx = log_in_account(ctx, ctx.reviewer.person)
      milestone_id = ctx.milestone.id

      assert {200, res} = mutation(ctx.conn, [:projects, :delete_milestone], %{
        milestone_id: Paths.milestone_id(ctx.milestone)
      })

      assert res.success == true

      # Verify milestone is deleted
      assert Repo.get(Operately.Projects.Milestone, milestone_id) == nil
    end

    test "it creates an activity when milestone is deleted", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      before_count = count_activities(ctx.milestone.id, "milestone_deleting")
      milestone_name = ctx.milestone.title

      assert {200, _} = mutation(ctx.conn, [:projects, :delete_milestone], %{
        milestone_id: Paths.milestone_id(ctx.milestone)
      })

      after_count = count_activities(ctx.milestone.id, "milestone_deleting")
      assert after_count == before_count + 1

      activity = get_activity(ctx.milestone.id, "milestone_deleting")
      assert activity.content["milestone_id"] == ctx.milestone.id
      assert activity.content["project_id"] == ctx.project.id
      assert activity.content["company_id"] == ctx.project.company_id
      assert activity.content["space_id"] == ctx.project.group_id
      assert activity.content["milestone_name"] == milestone_name
    end

    test "it works with milestones from different projects", ctx do
      ctx =
        ctx
        |> Factory.add_project(:other_project, :engineering)
        |> Factory.add_project_milestone(:other_milestone, :other_project)
        |> Factory.log_in_person(:creator)

      milestone1_id = ctx.milestone.id
      milestone2_id = ctx.other_milestone.id

      # Delete milestone from first project
      assert {200, res1} = mutation(ctx.conn, [:projects, :delete_milestone], %{
        milestone_id: Paths.milestone_id(ctx.milestone)
      })

      # Delete milestone from second project
      assert {200, res2} = mutation(ctx.conn, [:projects, :delete_milestone], %{
        milestone_id: Paths.milestone_id(ctx.other_milestone)
      })

      assert res1.success == true
      assert res2.success == true

      # Verify both milestones are deleted
      assert Repo.get(Operately.Projects.Milestone, milestone1_id) == nil
      assert Repo.get(Operately.Projects.Milestone, milestone2_id) == nil
    end

    test "it handles deletion of milestone with no tasks", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      milestone_id = ctx.milestone.id

      # Ensure milestone has no tasks (should be the default)
      tasks = Operately.Tasks.list_tasks(%{milestone_id: milestone_id})
      assert length(tasks) == 0

      assert {200, res} = mutation(ctx.conn, [:projects, :delete_milestone], %{
        milestone_id: Paths.milestone_id(ctx.milestone)
      })

      assert res.success == true
      assert Repo.get(Operately.Projects.Milestone, milestone_id) == nil
    end

    test "it handles deletion of milestone with description", ctx do
      # Set up milestone with description
      description = %{"type" => "doc", "content" => [%{"type" => "paragraph", "content" => [%{"type" => "text", "text" => "Test description"}]}]}
      {:ok, milestone_with_desc} = Operately.Projects.update_milestone(ctx.milestone, %{description: description})

      ctx = %{ctx | milestone: milestone_with_desc}
      ctx = Factory.log_in_person(ctx, :creator)
      milestone_id = ctx.milestone.id

      assert {200, res} = mutation(ctx.conn, [:projects, :delete_milestone], %{
        milestone_id: Paths.milestone_id(ctx.milestone)
      })

      assert res.success == true
      assert Repo.get(Operately.Projects.Milestone, milestone_id) == nil
    end

    test "it handles deletion of milestone with timeframe", ctx do
      # Set up milestone with timeframe
      timeframe = %{
        contextual_start_date: %{date: "2025-01-01", date_type: "day", value: "Jan 1, 2025"},
        contextual_end_date: %{date: "2025-12-31", date_type: "day", value: "Dec 31, 2025"}
      }
      {:ok, milestone_with_timeframe} = Operately.Projects.update_milestone(ctx.milestone, %{timeframe: timeframe})

      ctx = %{ctx | milestone: milestone_with_timeframe}
      ctx = Factory.log_in_person(ctx, :creator)
      milestone_id = ctx.milestone.id

      assert {200, res} = mutation(ctx.conn, [:projects, :delete_milestone], %{
        milestone_id: Paths.milestone_id(ctx.milestone)
      })

      assert res.success == true
      assert Repo.get(Operately.Projects.Milestone, milestone_id) == nil
    end
  end

  #
  # Utility functions
  #

  import Ecto.Query, only: [from: 2]

  defp count_task_activities(task, action) do
    from(a in Operately.Activities.Activity,
      where: a.action == ^action and a.content["task_id"] == ^task.id
    )
    |> Repo.aggregate(:count)
  end

  defp count_activities(milestone_id, action) do
    from(a in Operately.Activities.Activity,
      where: a.action == ^action and a.content["milestone_id"] == ^milestone_id
    )
    |> Repo.aggregate(:count)
  end

  defp get_activity(milestone_id, action) do
    from(a in Operately.Activities.Activity,
      where: a.action == ^action and a.content["milestone_id"] == ^milestone_id,
      order_by: [desc: a.inserted_at],
      limit: 1
    )
    |> Repo.one()
  end

  defp get_activity(milestone: milestone, action: action) do
    from(a in Operately.Activities.Activity,
      where: a.action == ^action and a.content["milestone_id"] == ^milestone.id,
      order_by: [desc: a.inserted_at],
      limit: 1
    )
    |> Repo.one()
  end

  defp subscription_count(subscription_list_id, person_id) do
    query =
      from s in Operately.Notifications.Subscription,
        where: s.subscription_list_id == ^subscription_list_id and s.person_id == ^person_id

    Repo.aggregate(query, :count, :id)
  end
end
