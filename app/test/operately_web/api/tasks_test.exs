defmodule OperatelyWeb.Api.ProjectTasksTest do
  alias Operately.Support.RichText
  alias Operately.Projects.Contributor
  alias Operately.Access.Binding
  alias Operately.Notifications.{BufferedEmailWorker, EmailWorker}

  import Ecto.Query, only: [from: 2]
  import Swoosh.TestAssertions
  use OperatelyWeb.TurboCase
  use Operately.Support.Notifications
  use Oban.Testing, repo: Operately.Repo

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:engineering)
    |> Factory.add_project(:project, :engineering)
    |> Factory.add_space_member(:new_champion, :engineering)
    |> Factory.add_project_milestone(:milestone, :project)
    |> Factory.add_project_task(:task, :milestone)
  end

  test "archived boards reject task writes without side effects", ctx do
    ctx = ctx |> Factory.create_space_task(:space_task, :engineering) |> Factory.log_in_person(:creator)
    board = Repo.get!(Operately.Tasks.TaskBoard, ctx.space_task.board_id)
    board = board |> Ecto.Changeset.change(archived_at: ~N[2026-11-11 12:00:00]) |> Repo.update!()
    activity_count = Repo.aggregate(Operately.Activities.Activity, :count)
    inputs = %{task_id: ctx.space_task.id, type: "space"}
    status = ctx.space_task.task_status |> Map.from_struct() |> Map.update!(:color, &to_string/1)

    for {endpoint, fields} <- [
      {:update_name, %{name: "Changed"}},
      {:update_due_date, %{due_date: nil}},
      {:update_reminders, %{reminders: []}},
      {:update_assignee, %{assignee_id: ctx.creator.id}},
      {:update_status, %{status: status}},
      {:delete, %{}}
    ] do
      assert {400, %{details: %{code: "task_board_archived"}}} = mutation(ctx.conn, [:tasks, endpoint], Map.merge(inputs, fields))
    end

    assert Repo.reload!(ctx.space_task).name == ctx.space_task.name
    assert Repo.reload!(board) == board
    assert Repo.aggregate(Operately.Activities.Activity, :count) == activity_count
  end

  test "archived boards allow task description updates", ctx do
    ctx = ctx |> Factory.create_space_task(:space_task, :engineering) |> Factory.log_in_person(:creator)
    Repo.get!(Operately.Tasks.TaskBoard, ctx.space_task.board_id)
    |> Ecto.Changeset.change(archived_at: ~N[2026-11-11 12:00:00])
    |> Repo.update!()

    description = RichText.rich_text("Changed")

    assert {200, _} = mutation(ctx.conn, [:tasks, :update_description], %{
      task_id: ctx.space_task.id, type: "space", description: Jason.encode!(description)
    })

    assert Repo.reload!(ctx.space_task).description == description
  end

  test "rejects explicit creation on an archived board", ctx do
    ctx = Factory.log_in_person(ctx, :creator)
    {:ok, board} = Operately.Operations.TaskBoardCreating.run(ctx.creator, ctx.engineering, "Archived")
    board |> Ecto.Changeset.change(archived_at: ~N[2026-11-11 12:00:00]) |> Repo.update!()
    count = Repo.aggregate(Operately.Tasks.Task, :count)
    assert {400, %{details: %{code: "task_board_archived"}}} = mutation(ctx.conn, [:tasks, :create], %{
      type: "space", id: ctx.engineering.id, board_id: board.id, name: "Blocked", due_date: nil
    })
    assert Repo.aggregate(Operately.Tasks.Task, :count) == count
  end

  describe "board storage compatibility" do
    setup ctx do
      Factory.log_in_person(ctx, :creator)
    end

    test "space-only creation uses its persisted default after another board is added", ctx do
      alias Operately.Tasks.TaskBoard
      other = Repo.insert!(%TaskBoard{space_id: ctx.engineering.id, name: "Other", position: -1})
      before = Repo.reload!(ctx.engineering)
      assert {200, response} = mutation(ctx.conn, [:tasks, :create], %{type: "space", id: Paths.space_id(ctx.engineering), name: "Default task", due_date: nil})
      {:ok, id} = OperatelyWeb.Api.Types.Id.decode(response.task.id)
      task = Repo.get!(Operately.Tasks.Task, id)
      assert task.board_id == before.default_task_board_id
      assert Repo.reload!(other).tasks_kanban_state == %{}
      board = Repo.get!(TaskBoard, task.board_id)
      assert Paths.task_id(task) in board.tasks_kanban_state[task.task_status.value]
    end

    test "task-specific status changes and deletion synchronize only its own board", ctx do
      alias Operately.Tasks.TaskBoard
      board = Repo.insert!(%TaskBoard{space_id: ctx.engineering.id, name: "Other", task_statuses: Repo.get!(Operately.Tasks.TaskBoard, ctx.engineering.default_task_board_id).task_statuses})
      ctx = Factory.create_space_task(ctx, :board_task, :engineering, board_id: board.id)
      default = Repo.get!(TaskBoard, ctx.engineering.default_task_board_id)
      status = Enum.find(board.task_statuses, & &1.closed) |> Map.from_struct() |> Map.update!(:color, &to_string/1)
      assert {200, _} = mutation(ctx.conn, [:tasks, :update_status], %{task_id: Paths.task_id(ctx.board_task), type: "space", status: status})
      assert Repo.reload!(board).tasks_kanban_state[status.value] == [Paths.task_id(ctx.board_task)]
      assert {200, _} = mutation(ctx.conn, [:tasks, :delete], %{task_id: Paths.task_id(ctx.board_task), type: "space"})
      assert Repo.reload!(board).tasks_kanban_state |> Map.values() |> List.flatten() == []
      assert Repo.reload!(default) == default
    end

    test "missing defaults reject creation without initializing a board", ctx do
      ctx.engineering |> Ecto.Changeset.change(default_task_board_id: nil) |> Repo.update!()
      count = Repo.aggregate(Operately.Tasks.TaskBoard, :count)
      assert {400, _} = mutation(ctx.conn, [:tasks, :create], %{type: "space", id: Paths.space_id(ctx.engineering), name: "No destination", due_date: nil})
      assert Repo.aggregate(Operately.Tasks.TaskBoard, :count) == count
    end
  end

  describe "assignee company boundaries" do
    setup ctx do
      ctx
      |> Factory.create_space_task(:space_task, :engineering)
      |> Factory.add_task_assignee(:existing_assignee, :task, :creator)
      |> Factory.add_task_assignee(:existing_space_assignee, :space_task, :creator)
      |> Factory.log_in_person(:creator)
      |> Factory.add_api_token(:write_token, :creator, read_only: false)
    end

    for type <- [:project, :space], endpoint <- [:create, :update_assignee] do
      @task_type type
      @endpoint endpoint

      test "#{@endpoint} rejects foreign #{@task_type} task assignees without writes", ctx do
        foreign_person = Factory.setup(%{}).creator
        assert {:error, :not_found} = Operately.Projects.Project.get(foreign_person, id: ctx.project.id)
        before = task_access_snapshot()

        for assignees <- [%{assignee_id: foreign_person.id}, %{assignee_ids: [ctx.new_champion.id, foreign_person.id]}] do
          inputs = Map.merge(task_boundary_inputs(ctx, @task_type, @endpoint), assignees)
          assert {400, _} = mutation(ctx.conn, [:tasks, @endpoint], inputs)
          assert task_access_snapshot() == before
          assert {400, _} = external_mutation(ctx.conn, ctx.write_token, "tasks/#{@endpoint}", inputs)
          assert task_access_snapshot() == before
        end
      end
    end

    test "rejects foreign task destinations despite existing access", ctx do
      foreign =
        %{}
        |> Factory.setup()
        |> Factory.add_space(:engineering)
        |> Factory.add_project(:project, :engineering)
        |> Factory.add_project_milestone(:milestone, :project)
        |> Factory.add_project_task(:task, :milestone)
        |> Factory.create_space_task(:space_task, :engineering)

      for scope <- [[project_id: foreign.project.id], [group_id: foreign.engineering.id]] do
        context = Operately.Access.get_context!(scope)
        {:ok, _} = Operately.Access.bind_person(context, ctx.creator.id, Binding.full_access())
      end

      before = task_access_snapshot()

      for type <- [:project, :space], endpoint <- [:create, :update_assignee] do
        inputs = task_boundary_inputs(foreign, type, endpoint) |> Map.put(:assignee_id, ctx.creator.id)
        assert {404, _} = mutation(ctx.conn, [:tasks, endpoint], inputs)
        assert task_access_snapshot() == before
      end
    end
  end

  describe "explicit board selection" do
    setup ctx do
      board = Repo.insert!(%Operately.Tasks.TaskBoard{space_id: ctx.engineering.id, name: "Other", task_statuses: Repo.get!(Operately.Tasks.TaskBoard, ctx.engineering.default_task_board_id).task_statuses})
      ctx |> Factory.log_in_person(:creator) |> Map.put(:board, board)
    end

    test "creates on the selected board and keeps legacy space fields on the default", ctx do
      assert {200, response} = mutation(ctx.conn, [:tasks, :create], %{
        type: "space", id: Paths.space_id(ctx.engineering), board_id: ctx.board.id, name: "Selected", due_date: nil
      })
      assert response.task.board_id == Operately.ShortUuid.encode!(ctx.board.id)
      assert {200, %{space: space}} = query(ctx.conn, [:spaces, :get], %{id: Paths.space_id(ctx.engineering)})
      assert Map.new(space.tasks_kanban_state, fn {key, ids} -> {to_string(key), ids} end) == Repo.get!(Operately.Tasks.TaskBoard, ctx.engineering.default_task_board_id).tasks_kanban_state
      assert response.task.id in List.flatten(Map.values(Repo.reload!(ctx.board).tasks_kanban_state))
    end

    test "missing default returns active candidates and explicit selection still works", ctx do
      ctx.engineering |> Ecto.Changeset.change(default_task_board_id: nil) |> Repo.update!()
      inputs = %{type: "space", id: Paths.space_id(ctx.engineering), name: "Selected", due_date: nil}
      assert {400, response} = mutation(ctx.conn, [:tasks, :create], inputs)
      assert response.details.code == "default_task_board_unavailable"
      assert Enum.any?(response.details.candidates, &(&1.id == Operately.ShortUuid.encode!(ctx.board.id)))
      assert {200, _} = mutation(ctx.conn, [:tasks, :create], Map.put(inputs, :board_id, ctx.board.id))
    end

    test "rejects project selectors, mismatched spaces, and archived boards", ctx do
      assert {400, _} = mutation(ctx.conn, [:tasks, :create], %{type: "project", id: Paths.project_id(ctx.project), board_id: ctx.board.id, name: "Invalid", due_date: nil})
      ctx = Factory.add_space(ctx, :other_space)
      assert {400, _} = mutation(ctx.conn, [:tasks, :create], %{type: "space", id: Paths.space_id(ctx.other_space), board_id: ctx.board.id, name: "Invalid", due_date: nil})
      ctx.board |> Ecto.Changeset.change(archived_at: ~N[2026-01-01 00:00:00]) |> Repo.update!()
      assert {400, response} = mutation(ctx.conn, [:tasks, :create], %{type: "space", id: Paths.space_id(ctx.engineering), board_id: ctx.board.id, name: "Invalid", due_date: nil})
      assert response.details.code == "task_board_archived"
    end
  end

  defp task_boundary_inputs(ctx, type, :create) do
    id = if type == :project, do: ctx.project.id, else: ctx.engineering.id
    %{type: Atom.to_string(type), id: id, name: "New task", due_date: nil}
  end

  defp task_boundary_inputs(ctx, type, :update_assignee) do
    task = if type == :project, do: ctx.task, else: ctx.space_task
    %{type: Atom.to_string(type), task_id: task.id}
  end

  defp task_access_snapshot do
    [
      Operately.Tasks.Task, Operately.Tasks.Assignee, Contributor, Binding,
      Operately.Notifications.SubscriptionList, Operately.Notifications.Subscription,
      Operately.Activities.Activity, Operately.Access.GroupMembership
    ]
    |> Enum.map(fn schema -> Repo.all(from(row in schema, order_by: row.id)) end)
  end

  describe "list tasks" do
    test "it requires authentication", ctx do
      assert {401, _} = query(ctx.conn, [:tasks, :list], %{})
    end

    test "it requires a project, space, or board selector", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, _} = query(ctx.conn, [:tasks, :list], %{})
    end

    test "it returns not found for non-existent project", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {404, _} = query(ctx.conn, [:tasks, :list], %{
        project_id: Ecto.UUID.generate()
      })
    end

    test "it returns not found for non-space-members", ctx do
      ctx =
        ctx
        |> Factory.edit_project_company_members_access(:project, :no_access)
        |> Factory.add_company_member(:member)
        |> Factory.log_in_person(:member)

      assert {404, _} = query(ctx.conn, [:tasks, :list], %{
        project_id: Paths.project_id(ctx.project)
      })
    end

    test "it returns tasks for project creator", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = query(ctx.conn, [:tasks, :list], %{
        project_id: Paths.project_id(ctx.project)
      })

      assert length(res.tasks) == 1
      assert hd(res.tasks).id == Paths.task_id(ctx.task)
      assert hd(res.tasks).name == ctx.task.name
    end

    test "it returns tasks for space members with view access", ctx do
      ctx =
        ctx
        |> Factory.edit_project_company_members_access(:project, :no_access)
        |> Factory.edit_project_space_members_access(:project, :view_access)
        |> Factory.add_space_member(:space_member, :engineering)
        |> Factory.log_in_person(:space_member)

      assert {200, res} = query(ctx.conn, [:tasks, :list], %{
        project_id: Paths.project_id(ctx.project)
      })

      assert length(res.tasks) == 1
      assert hd(res.tasks).id == Paths.task_id(ctx.task)
    end

    test "it returns empty list when project has no tasks", ctx do
      ctx =
        ctx
        |> Factory.add_project(:empty_project, :engineering)
        |> Factory.log_in_person(:creator)

      assert {200, res} = query(ctx.conn, [:tasks, :list], %{
        project_id: Paths.project_id(ctx.empty_project)
      })

      assert res.tasks == []
    end

    test "it returns multiple tasks when project has multiple tasks", ctx do
      ctx =
        ctx
        |> Factory.add_project_task(:task2, :milestone)
        |> Factory.add_project_task(:task3, :milestone)
        |> Factory.log_in_person(:creator)

      assert {200, res} = query(ctx.conn, [:tasks, :list], %{
        project_id: Paths.project_id(ctx.project)
      })

      assert length(res.tasks) == 3
      task_ids = Enum.map(res.tasks, & &1.id)
      assert Paths.task_id(ctx.task) in task_ids
      assert Paths.task_id(ctx.task2) in task_ids
      assert Paths.task_id(ctx.task3) in task_ids
    end

    test "it includes comments_count for tasks", ctx do
      ctx =
        ctx
        |> Factory.preload(:task, :project)
        |> Factory.add_comment(:comment1, :task)
        |> Factory.add_comment(:comment2, :task)
        |> Factory.add_project_task(:task2, :milestone)
        |> Factory.log_in_person(:creator)

      assert {200, res} = query(ctx.conn, [:tasks, :list], %{
        project_id: Paths.project_id(ctx.project)
      })

      task_with_comments = Enum.find(res.tasks, &(&1.id == Paths.task_id(ctx.task)))
      task_without_comments = Enum.find(res.tasks, &(&1.id == Paths.task_id(ctx.task2)))

      assert task_with_comments.comments_count == 2
      assert task_without_comments.comments_count == 0
    end
  end

  describe "create task" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:tasks, :create], %{})
    end

    test "it requires an id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :create], %{name: "New Task", type: "project", milestone_id: nil, assignee_id: nil, due_date: nil})
      assert res.message == "Missing required fields: id"
    end

    test "it requires a type", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :create], %{id: Paths.project_id(ctx.project), name: "New Task", milestone_id: nil, assignee_id: nil, due_date: nil})
      assert res.message == "Missing required fields: type"
    end

    test "it requires a name", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :create], %{id: Paths.project_id(ctx.project), type: "project", milestone_id: Paths.milestone_id(ctx.milestone), assignee_id: nil, due_date: nil})
      assert res.message == "Missing required fields: name"
    end

    test "it creates a project task", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.project_id(ctx.project),
        type: "project",
        milestone_id: Paths.milestone_id(ctx.milestone),
        name: "Implement feature X",
        assignee_id: nil,
        due_date: nil
      })

      assert res.task.name == "Implement feature X"
      assert res.task.reminders == []

      {:ok, id} = OperatelyWeb.Api.Helpers.decode_id(res.task.id)
      task = Operately.Tasks.Task.get!(:system, id: id)

      assert task.name == "Implement feature X"
      assert task.milestone_id == ctx.milestone.id
      assert task.creator_id == ctx.creator.id
      assert task.reminders == []
    end

    test "it sends notifications to people mentioned in the description", ctx do
      use Operately.Support.Notifications

      ctx =
        ctx
        |> Factory.add_space_member(:mentioned_person, :engineering)
        |> Factory.log_in_person(:creator)

      description = RichText.rich_text(mentioned_people: [ctx.mentioned_person])

      {200, res} = Oban.Testing.with_testing_mode(:manual, fn ->
        mutation(ctx.conn, [:tasks, :create], %{
          id: Paths.project_id(ctx.project),
          type: "project",
          milestone_id: Paths.milestone_id(ctx.milestone),
          name: "Task with mention",
          description: description,
          assignee_id: nil,
          due_date: nil
        })
      end)

      {:ok, task_id} = OperatelyWeb.Api.Helpers.decode_id(res.task.id)
      action = "task_adding"
      activity = get_activity(task_id, action)

      task_id
      |> Operately.Tasks.get_task!()
      |> Operately.Tasks.Task.changeset(%{description: RichText.rich_text("Mention removed before dispatch")})
      |> Operately.Blobs.Attachments.track(nil)
      |> Repo.update!()

      assert 0 == notifications_count(action: action)

      Oban.Testing.with_testing_mode(:manual, fn ->
        dispatch_activity_notifications(activity.id)
      end)

      notifications = fetch_notifications(activity.id, action: action)

      assert 1 == notifications_count(action: action)
      assert hd(notifications).person_id == ctx.mentioned_person.id
      assert hd(notifications).should_send_email
      assert_enqueued worker: EmailWorker, args: %{notification_id: hd(notifications).id}
      refute_enqueued worker: BufferedEmailWorker

      flush_emails()
      assert :ok = Oban.Testing.perform_job(EmailWorker, %{notification_id: hd(notifications).id}, [])

      assert_email_sent(fn email ->
        {_name, email_address} = hd(email.to)

        email_address == ctx.mentioned_person.email &&
          email.subject =~ "mentioned you in the description for \"Task with mention\""
      end)
    end

    test "it subscribes the creator to the task", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.project_id(ctx.project),
        type: "project",
        milestone_id: Paths.milestone_id(ctx.milestone),
        name: "Subscription test task",
        assignee_id: nil,
        due_date: nil
      })

      {:ok, id} = OperatelyWeb.Api.Helpers.decode_id(res.task.id)
      task = Operately.Tasks.Task.get!(:system, id: id)

      assert {:ok, subscription} =
               Operately.Notifications.Subscription.get(:system,
                 subscription_list_id: task.subscription_list_id,
                 person_id: ctx.creator.id
               )

      assert subscription.type == :joined
      assert subscription.canceled == false
    end

    test "it sets default task_status when creating a task", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.project_id(ctx.project),
        type: "project",
        milestone_id: Paths.milestone_id(ctx.milestone),
        name: "Task with default status",
        assignee_id: nil,
        due_date: nil
      })

      {:ok, id} = OperatelyWeb.Api.Helpers.decode_id(res.task.id)
      task = Operately.Tasks.Task.get!(:system, id: id)
      default_status = Operately.Tasks.Status.default_task_status()

      assert task.task_status.value == default_status.value
      assert task.task_status.label == default_status.label
      assert task.task_status.color == default_status.color
      assert task.task_status.index == default_status.index
      assert task.task_status.closed == default_status.closed
      assert task.task_status.id
    end

    test "it creates a task with assignee", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.project_id(ctx.project),
        type: "project",
        milestone_id: Paths.milestone_id(ctx.milestone),
        name: "Task with assignee",
        assignee_id: Paths.person_id(ctx.creator),
        due_date: nil
      })
      assert res.task.name == "Task with assignee"

      # Verify assignee was created
      {:ok, id} = OperatelyWeb.Api.Helpers.decode_id(res.task.id)
      task = Operately.Tasks.Task.get!(:system, id: id, opts: [preload: [:assigned_people]])
      assert length(task.assigned_people) == 1
      assert hd(task.assigned_people).id == ctx.creator.id
    end

    test "it does not persist reminder rules by default for assigned tasks with due dates", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.project_id(ctx.project),
        type: "project",
        milestone_id: Paths.milestone_id(ctx.milestone),
        name: "Assigned task with due date",
        assignee_id: Paths.person_id(ctx.creator),
        due_date: %{date: "2026-06-03", date_type: "day", value: "Jun 3, 2026"}
      })

      assert res.task.reminders == []

      {:ok, id} = OperatelyWeb.Api.Helpers.decode_id(res.task.id)
      task = Operately.Tasks.Task.get!(:system, id: id, opts: [preload: [:assigned_people]])

      assert task.reminders == []
      assert length(task.assigned_people) == 1
    end

    test "it creates a task with multiple assignees", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:space_member, :engineering)
        |> Factory.log_in_person(:creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.project_id(ctx.project),
        type: "project",
        milestone_id: Paths.milestone_id(ctx.milestone),
        name: "Task with multiple assignees",
        assignee_ids: [Paths.person_id(ctx.creator), Paths.person_id(ctx.space_member)],
        due_date: nil
      })

      assignee_ids = Enum.map(res.task.assignees, & &1.id)

      assert Paths.person_id(ctx.creator) in assignee_ids
      assert Paths.person_id(ctx.space_member) in assignee_ids
    end

    test "it adds a contributor when creating a task with a new assignee", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:space_member, :engineering)
        |> Factory.log_in_person(:creator)

      refute Operately.Repo.get_by(Contributor, project_id: ctx.project.id, person_id: ctx.space_member.id)

      assert {200, _} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.project_id(ctx.project),
        type: "project",
        milestone_id: Paths.milestone_id(ctx.milestone),
        name: "Task with assignee",
        assignee_id: Paths.person_id(ctx.space_member),
        due_date: nil
      })

      contributor = Operately.Repo.get_by(Contributor, project_id: ctx.project.id, person_id: ctx.space_member.id)

      assert contributor
      assert contributor.responsibility == "contributor"
      assert contributor.role == :contributor
    end

    test "it creates a subscription for the assignee to the task", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:space_member, :engineering)
        |> Factory.log_in_person(:creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.project_id(ctx.project),
        type: "project",
        milestone_id: Paths.milestone_id(ctx.milestone),
        name: "Task with assignee",
        assignee_id: Paths.person_id(ctx.space_member),
        due_date: nil
      })

      {:ok, task_id} = OperatelyWeb.Api.Helpers.decode_id(res.task.id)
      task = Operately.Tasks.Task.get!(:system, id: task_id)

      # Verify subscription was created for the assignee on the task's subscription list
      assert {:ok, subscription} = Operately.Notifications.Subscription.get(:system, subscription_list_id: task.subscription_list_id, person_id: ctx.space_member.id)
      assert subscription.type == :invited
      assert subscription.canceled == false
    end

    test "it keeps a mentioned assignee subscription invited", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:space_member, :engineering)
        |> Factory.log_in_person(:creator)

      description = RichText.rich_text(mentioned_people: [ctx.space_member])

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.project_id(ctx.project),
        type: "project",
        milestone_id: Paths.milestone_id(ctx.milestone),
        name: "Task with mentioned assignee",
        description: description,
        assignee_id: Paths.person_id(ctx.space_member),
        due_date: nil
      })

      {:ok, task_id} = OperatelyWeb.Api.Helpers.decode_id(res.task.id)
      task = Operately.Tasks.Task.get!(:system, id: task_id)

      assert {:ok, subscription} = Operately.Notifications.Subscription.get(:system, subscription_list_id: task.subscription_list_id, person_id: ctx.space_member.id)
      assert subscription.type == :invited
      refute subscription.canceled
    end

    test "it creates a subscription for the new contributor when assigning a task", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:space_member, :engineering)
        |> Factory.log_in_person(:creator)

      # Verify the space member is not a contributor yet
      refute Operately.Repo.get_by(Contributor, project_id: ctx.project.id, person_id: ctx.space_member.id)

      # Verify no subscription exists
      project = Operately.Repo.preload(ctx.project, :subscription_list)
      assert {:error, :not_found} = Operately.Notifications.Subscription.get(:system, subscription_list_id: project.subscription_list_id, person_id: ctx.space_member.id)

      assert {200, _} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.project_id(ctx.project),
        type: "project",
        milestone_id: Paths.milestone_id(ctx.milestone),
        name: "Task with assignee",
        assignee_id: Paths.person_id(ctx.space_member),
        due_date: nil
      })

      # Verify subscription was created
      assert {:ok, subscription} = Operately.Notifications.Subscription.get(:system, subscription_list_id: project.subscription_list_id, person_id: ctx.space_member.id)
      assert subscription.type == :invited
      assert subscription.canceled == false
    end

    test "it creates a task with due date", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      due_date = %{
        date: "2026-06-01",
        date_type: "day",
        value: "Jun 1, 2026"
      }

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.project_id(ctx.project),
        type: "project",
        milestone_id: Paths.milestone_id(ctx.milestone),
        name: "Task with due date",
        assignee_id: nil,
        due_date: due_date
      })
      assert res.task.name == "Task with due date"
      assert res.task.due_date == with_typename(due_date, "contextual_date")
    end

    test "it creates an activity", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      before_count = count_activities(ctx.project.id, "task_adding")

      assert {200, _} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.project_id(ctx.project),
        type: "project",
        milestone_id: Paths.milestone_id(ctx.milestone),
        name: "Activity test task",
        assignee_id: nil,
        due_date: nil
      })

      after_count = count_activities(ctx.project.id, "task_adding")
      assert after_count == before_count + 1
    end

    test "it returns forbidden for non-project members", ctx do
      ctx =
        ctx
        |> Factory.edit_project_company_members_access(:project, :view_access)
        |> Factory.add_company_member(:member)
        |> Factory.log_in_person(:member)

      assert {403, _} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.project_id(ctx.project),
        type: "project",
        milestone_id: Paths.milestone_id(ctx.milestone),
        name: "Forbidden task",
        assignee_id: nil,
        due_date: nil
      })
    end

    test "it returns not found for non-existent project", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {404, _} = mutation(ctx.conn, [:tasks, :create], %{
        id: Ecto.UUID.generate(),
        type: "project",
        milestone_id: Paths.milestone_id(ctx.milestone),
        name: "Task for missing milestone",
        assignee_id: nil,
        due_date: nil
      })
    end

    test "it creates task without milestone_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.project_id(ctx.project),
        type: "project",
        milestone_id: nil,
        name: "Task without milestone",
        assignee_id: nil,
        due_date: nil
      })

      assert res.task.name == "Task without milestone"

      {:ok, id} = OperatelyWeb.Api.Helpers.decode_id(res.task.id)
      task = Operately.Tasks.Task.get!(:system, id: id)

      assert task.name == "Task without milestone"
      assert task.project_id == ctx.project.id
      assert task.milestone_id == nil
      assert task.creator_id == ctx.creator.id
    end

    test "it creates task when milestone_id is omitted", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.project_id(ctx.project),
        type: "project",
        name: "Task with omitted milestone_id",
        assignee_id: nil,
        due_date: nil
      })

      assert res.task.name == "Task with omitted milestone_id"

      {:ok, id} = OperatelyWeb.Api.Helpers.decode_id(res.task.id)
      task = Operately.Tasks.Task.get!(:system, id: id)

      assert task.name == "Task with omitted milestone_id"
      assert task.project_id == ctx.project.id
      assert task.milestone_id == nil
      assert task.creator_id == ctx.creator.id
    end

    test "it doesn't create task if milestone doesn't belong to project", ctx do
      ctx =
        ctx
        |> Factory.log_in_person(:creator)
        |> Factory.add_project(:project2, :engineering)

      assert {400, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.project_id(ctx.project2),
        type: "project",
        milestone_id: Paths.milestone_id(ctx.milestone),
        name: "Task without milestone",
        assignee_id: nil,
        due_date: nil
      })

      assert res.message == "Milestone must belong to the same project as the task"
    end

    test "it validates status when provided", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      # Pick a status from the project
      status_struct = List.first(Operately.Projects.Project.task_statuses(ctx.project))
      status = Map.from_struct(status_struct) |> Map.put(:color, Atom.to_string(status_struct.color))

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.project_id(ctx.project),
        type: "project",
        milestone_id: Paths.milestone_id(ctx.milestone),
        name: "Task with status",
        assignee_id: nil,
        due_date: nil,
        status: status
      })

      assert res.task.status.id == status.id
    end

    test "it uses the board's current closed status when creating a task", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      closed_status = Enum.find(Operately.Projects.Project.task_statuses(ctx.project), & &1.closed)
      status = Map.from_struct(closed_status) |> Map.merge(%{color: Atom.to_string(closed_status.color), closed: false, value: "outdated"})

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.project_id(ctx.project),
        type: "project",
        milestone_id: Paths.milestone_id(ctx.milestone),
        name: "Already completed task",
        assignee_id: nil,
        due_date: nil,
        status: status
      })

      {:ok, id} = OperatelyWeb.Api.Helpers.decode_id(res.task.id)
      task = Operately.Tasks.Task.get!(:system, id: id)

      assert task.closed_at
      assert res.task.closed_at
      assert task.task_status == closed_status
    end

    test "it rejects invalid status", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      invalid_status = %{
        id: "invalid",
        label: "Invalid",
        color: "red",
        index: 99,
        value: "invalid",
        closed: false
      }

      assert {400, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.project_id(ctx.project),
        type: "project",
        milestone_id: Paths.milestone_id(ctx.milestone),
        name: "Task with invalid status",
        assignee_id: nil,
        due_date: nil,
        status: invalid_status
      })

      assert res.message == "Invalid status"
    end

    test "it selects default status with priority: gray -> blue -> any", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      gray = %{id: "gray", label: "Gray", color: "gray", index: 0, value: "gray_status", closed: false}
      blue = %{id: "blue", label: "Blue", color: "blue", index: 1, value: "blue_status", closed: false}
      green = %{id: "green", label: "Green", color: "green", index: 2, value: "green_status", closed: false}

      # Case 1: Gray exists
      {:ok, project} = Operately.Projects.update_project(ctx.project, %{task_statuses: [green, blue, gray]})

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.project_id(project),
        type: "project",
        milestone_id: Paths.milestone_id(ctx.milestone),
        name: "Task 1",
        assignee_id: nil,
        due_date: nil,
      })
      assert res.task.status.value == "gray_status"

      # Case 2: No Gray, but Blue exists
      {:ok, project} = Operately.Projects.update_project(project, %{task_statuses: [green, blue]})

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.project_id(project),
        type: "project",
        milestone_id: Paths.milestone_id(ctx.milestone),
        name: "Task 2",
        assignee_id: nil,
        due_date: nil,
      })
      assert res.task.status.value == "blue_status"

      # Case 3: Neither Gray nor Blue
      {:ok, project} = Operately.Projects.update_project(project, %{task_statuses: [green]})

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.project_id(project),
        type: "project",
        milestone_id: Paths.milestone_id(ctx.milestone),
        name: "Task 3",
        assignee_id: nil,
        due_date: nil,
      })
      assert res.task.status.value == "green_status"
    end
  end

  describe "create space task" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:tasks, :create], %{})
    end

    test "it returns forbidden for non-space members", ctx do
      ctx =
        ctx
        |> Factory.add_space(:comment_only_space, [company_permissions: Binding.comment_access()])
        |> Factory.add_company_member(:member)
        |> Factory.log_in_person(:member)

      assert {403, _} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.space_id(ctx.comment_only_space),
        type: "space",
        milestone_id: nil,
        name: "Forbidden task",
        assignee_id: nil,
        due_date: nil
      })
    end

    test "it requires an id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :create], %{name: "New Task", type: "space", assignee_id: nil, due_date: nil})
      assert res.message == "Missing required fields: id"
    end

    test "it requires a type", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :create], %{id: Paths.space_id(ctx.engineering), name: "New Task", assignee_id: nil, due_date: nil})
      assert res.message == "Missing required fields: type"
    end

    test "it requires a name", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :create], %{id: Paths.space_id(ctx.engineering), type: "space", assignee_id: nil, due_date: nil})
      assert res.message == "Missing required fields: name"
    end

    test "it creates a space task", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.space_id(ctx.engineering),
        type: "space",
        milestone_id: nil,
        name: "Space task",
        assignee_id: nil,
        due_date: nil
      })

      assert res.task.name == "Space task"
      assert res.task.milestone == nil

      {:ok, id} = OperatelyWeb.Api.Helpers.decode_id(res.task.id)
      task = Operately.Tasks.Task.get!(:system, id: id)

      assert task.name == "Space task"
      assert task.space_id == ctx.engineering.id
      assert task.project_id == nil
      assert task.milestone_id == nil
      assert task.creator_id == ctx.creator.id
    end

    test "it subscribes the creator to the space task", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.space_id(ctx.engineering),
        type: "space",
        milestone_id: nil,
        name: "Space subscription task",
        assignee_id: nil,
        due_date: nil
      })

      {:ok, id} = OperatelyWeb.Api.Helpers.decode_id(res.task.id)
      task = Operately.Tasks.Task.get!(:system, id: id)
      {:ok, subscription_list} = Operately.Notifications.SubscriptionList.get(:system, id: task.subscription_list_id)

      assert {:ok, subscription} =
               Operately.Notifications.Subscription.get(:system,
                 subscription_list_id: task.subscription_list_id,
                 person_id: ctx.creator.id
               )

      assert subscription_list.parent_type == :space_task
      assert subscription.type == :joined
      assert subscription.canceled == false
    end

    test "it sets default task_status when creating a space task", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.space_id(ctx.engineering),
        type: "space",
        milestone_id: nil,
        name: "Task with default status",
        assignee_id: nil,
        due_date: nil
      })

      {:ok, id} = OperatelyWeb.Api.Helpers.decode_id(res.task.id)
      task = Operately.Tasks.Task.get!(:system, id: id)
      default_status = Operately.Tasks.Status.default_task_status()

      assert task.task_status.value == default_status.value
      assert task.task_status.label == default_status.label
      assert task.task_status.color == default_status.color
      assert task.task_status.index == default_status.index
      assert task.task_status.closed == default_status.closed
      assert task.task_status.id
    end

    test "it creates a space task with assignee", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.space_id(ctx.engineering),
        type: "space",
        milestone_id: nil,
        name: "Task with assignee",
        assignee_id: Paths.person_id(ctx.creator),
        due_date: nil
      })
      assert res.task.name == "Task with assignee"

      {:ok, id} = OperatelyWeb.Api.Helpers.decode_id(res.task.id)
      task = Operately.Tasks.Task.get!(:system, id: id, opts: [preload: [:assigned_people]])
      assert length(task.assigned_people) == 1
      assert hd(task.assigned_people).id == ctx.creator.id
    end

    test "it does not add contributor when creating space task with assignee", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:space_member, :engineering)
        |> Factory.log_in_person(:creator)

      assert {200, _} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.space_id(ctx.engineering),
        type: "space",
        milestone_id: nil,
        name: "Task with assignee",
        assignee_id: Paths.person_id(ctx.space_member),
        due_date: nil
      })

      refute Operately.Repo.get_by(Contributor, person_id: ctx.space_member.id)
    end

    test "it creates a space task with due date", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      due_date = %{
        date: "2026-06-01",
        date_type: "day",
        value: "Jun 1, 2026"
      }

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.space_id(ctx.engineering),
        type: "space",
        milestone_id: nil,
        name: "Task with due date",
        assignee_id: nil,
        due_date: due_date
      })
      assert res.task.name == "Task with due date"
      assert res.task.due_date == with_typename(due_date, "contextual_date")
    end

    test "it creates an activity for space task", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      before_count = count_space_activities(ctx.engineering.id, "task_adding")

      assert {200, _} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.space_id(ctx.engineering),
        type: "space",
        milestone_id: nil,
        name: "Activity test task",
        assignee_id: nil,
        due_date: nil
      })

      after_count = count_space_activities(ctx.engineering.id, "task_adding")
      assert after_count == before_count + 1
    end

    test "it returns not found for non-existent space", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {404, _} = mutation(ctx.conn, [:tasks, :create], %{
        id: Ecto.UUID.generate(),
        type: "space",
        milestone_id: nil,
        name: "Task for missing space",
        assignee_id: nil,
        due_date: nil
      })
    end

    test "it ignores milestone_id for space tasks", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.space_id(ctx.engineering),
        type: "space",
        milestone_id: Paths.milestone_id(ctx.milestone),
        name: "Task with ignored milestone",
        assignee_id: nil,
        due_date: nil
      })

      {:ok, id} = OperatelyWeb.Api.Helpers.decode_id(res.task.id)
      task = Operately.Tasks.Task.get!(:system, id: id)

      assert task.milestone_id == nil
      assert res.task.milestone == nil
    end

    test "it adds the task to the space kanban state and returns the updated space", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      space_before = Operately.Groups.get_group!(ctx.engineering.id)
      kanban_state_before = Repo.get!(Operately.Tasks.TaskBoard, space_before.default_task_board_id).tasks_kanban_state

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.space_id(ctx.engineering),
        type: "space",
        milestone_id: nil,
        name: "Task for kanban test",
        assignee_id: nil,
        due_date: nil
      })

      assert res.updated_space
      assert res.updated_space.id == Paths.space_id(ctx.engineering)

      space_after = Operately.Groups.get_group!(ctx.engineering.id)
      kanban_state_after = Repo.get!(Operately.Tasks.TaskBoard, space_after.default_task_board_id).tasks_kanban_state

      refute kanban_state_before == kanban_state_after
      assert Map.has_key?(kanban_state_after, "pending")
      assert res.task.id in kanban_state_after["pending"]
    end

    test "it uses default status when none provided for space task", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.space_id(ctx.engineering),
        type: "space",
        milestone_id: nil,
        name: "Task with default status",
        assignee_id: nil,
        due_date: nil
      })

      default_status = Operately.Tasks.Status.default_task_status()
      assert res.task.status.value == default_status.value
    end

    test "it rejects invalid status for space task", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      invalid_status = %{
        id: "invalid",
        label: "Invalid",
        color: "red",
        index: 99,
        value: "invalid_status",
        closed: false
      }

      assert {400, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.space_id(ctx.engineering),
        type: "space",
        milestone_id: nil,
        name: "Task with invalid status",
        assignee_id: nil,
        due_date: nil,
        status: invalid_status
      })

      assert res.message == "Invalid status"
    end

    test "it returns updated_space but not updated_milestone for space tasks", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :create], %{
        id: Paths.space_id(ctx.engineering),
        type: "space",
        milestone_id: nil,
        name: "Space task response test",
        assignee_id: nil,
        due_date: nil
      })

      assert res.updated_space
      assert Map.has_key?(res, :updated_milestone) == false
    end
  end

  describe "update task status" do
    @done_status %{
      id: "done",
      label: "Done",
      color: "green",
      index: 0,
      value: "done",
      closed: true
    }

    @pending_status %{
      id: "pending",
      label: "Pending",
      color: "gray",
      index: 1,
      value: "pending",
      closed: false
    }

    setup ctx do
      {:ok, project} = Operately.Projects.update_project(ctx.project, %{task_statuses: [@pending_status, @done_status]})
      %{project: project}
    end

    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:tasks, :update_status], %{})
    end

    test "it requires a task_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} =
               mutation(ctx.conn, [:tasks, :update_status], %{status: @done_status, type: "project"})

      assert res.message == "Missing required fields: task_id"
    end

    test "it requires a status", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :update_status], %{task_id: Paths.task_id(ctx.task), type: "project"})
      assert res.message == "Missing required fields: status"
    end

    test "it requires a type", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :update_status], %{
        task_id: Paths.task_id(ctx.task),
        status: @done_status
      })

      assert res.message == "Missing required fields: type"
    end

    test "it updates a task status", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :update_status], %{
        task_id: Paths.task_id(ctx.task),
        status: @done_status,
        type: "project"
      })

      assert res.task.status.value == "done"
      assert res.task.status.closed == true

      updated_task = Operately.Repo.reload(ctx.task)
      assert updated_task.status == "done"
      assert updated_task.closed_at
      assert res.task.closed_at
    end

    test "it clears completion timestamp when a task is reopened", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_status], %{
        task_id: Paths.task_id(ctx.task),
        status: @done_status,
        type: "project"
      })

      closed_task = Operately.Repo.reload(ctx.task)
      assert closed_task.closed_at

      assert {200, res} = mutation(ctx.conn, [:tasks, :update_status], %{
        task_id: Paths.task_id(ctx.task),
        status: @pending_status,
        type: "project"
      })

      assert res.task.status.value == "pending"

      reopened_task = Operately.Repo.reload(ctx.task)
      refute reopened_task.closed_at
      assert reopened_task.reopened_at
    end

    test "it creates an activity when status is updated", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      before_count = count_activities(ctx.project.id, "task_status_updating")

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_status], %{
        task_id: Paths.task_id(ctx.task),
        status: @done_status,
        type: "project"
      })

      after_count = count_activities(ctx.project.id, "task_status_updating")
      assert after_count == before_count + 1
    end

    test "it updates a space task status", ctx do
      ctx =
        ctx
        |> Factory.create_space_task(:space_task, :engineering)
        |> Factory.log_in_person(:creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :update_status], %{
        task_id: Paths.task_id(ctx.space_task),
        status: Enum.find(Repo.get!(Operately.Tasks.TaskBoard, ctx.engineering.default_task_board_id).task_statuses, & &1.closed) |> Map.from_struct() |> Map.update!(:color, &to_string/1),
        type: "space"
      })

      assert res.task.status.value == "done"
      assert res.task.status.closed == true

      updated_task = Operately.Repo.reload(ctx.space_task)
      assert updated_task.status == "done"
    end
  end

  describe "update task due date" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:tasks, :update_due_date], %{})
    end

    test "it requires a task_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :update_due_date], %{
        due_date: %{date: "2026-01-01", date_type: "day"},
        type: "project"
      })
      assert res.message == "Missing required fields: task_id"
    end

    test "it requires a type", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :update_due_date], %{
        task_id: Paths.task_id(ctx.task),
        due_date: %{date: "2026-01-01", date_type: "day"}
      })
      assert res.message == "Missing required fields: type"
    end

    test "it updates a task due date", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      due_date = %{
        date: "2026-06-01",
        date_type: "day",
        value: "Jun 1, 2026"
      }

      assert {200, res} = mutation(ctx.conn, [:tasks, :update_due_date], %{
        task_id: Paths.task_id(ctx.task),
        due_date: due_date,
        type: "project"
      })

      assert res.task.due_date == with_typename(due_date, "contextual_date")

      updated_task = Operately.Repo.reload(ctx.task)
      # Convert struct to map for comparison
      normalized_due_date = %{
        "date" => updated_task.due_date.date |> Date.to_iso8601(),
        "date_type" => updated_task.due_date.date_type |> Atom.to_string(),
        "value" => updated_task.due_date.value
      }
      assert normalized_due_date == %{
        "date" => due_date.date,
        "date_type" => due_date.date_type,
        "value" => due_date.value
      }
    end

    test "it can remove a due date", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      # First set a due date
      due_date = %{
        date: "2026-06-01",
        date_type: "day",
        value: "Jun 1, 2026"
      }

      {:ok, task} = Operately.Tasks.update_task(ctx.task, %{due_date: due_date})
      # Convert struct to map for comparison
      normalized_due_date = %{
        "date" => task.due_date.date |> Date.to_iso8601(),
        "date_type" => task.due_date.date_type |> Atom.to_string(),
        "value" => task.due_date.value
      }
      assert normalized_due_date == %{
        "date" => due_date.date,
        "date_type" => due_date.date_type,
        "value" => due_date.value
      }

      # Then remove it
      assert {200, res} = mutation(ctx.conn, [:tasks, :update_due_date], %{
        task_id: Paths.task_id(ctx.task),
        due_date: nil,
        type: "project"
      })

      assert res.task.due_date == nil

      updated_task = Operately.Repo.reload(ctx.task)
      assert updated_task.due_date == nil
    end

    test "it removes due-relative reminders when removing a due date", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_due_date], %{
        task_id: Paths.task_id(ctx.task),
        due_date: %{date: "2026-06-01", date_type: "day", value: "Jun 1, 2026"},
        type: "project"
      })

      reminders = [
        %{type: "before_due", days: 3, date: nil},
        %{type: "due_day", days: nil, date: nil},
        %{type: "overdue", days: nil, date: nil},
        %{type: "on_date", days: nil, date: "2026-06-03"}
      ]

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_reminders], %{
        task_id: Paths.task_id(ctx.task),
        reminders: reminders,
        type: "project"
      })

      assert {200, res} = mutation(ctx.conn, [:tasks, :update_due_date], %{
        task_id: Paths.task_id(ctx.task),
        due_date: nil,
        type: "project"
      })

      assert res.task.reminders == with_typename([%{type: "on_date", days: nil, date: "2026-06-03"}], "task_reminder")

      updated_task = Operately.Repo.reload(ctx.task)
      assert Enum.map(updated_task.reminders, &Map.take(Map.from_struct(&1), [:type, :days, :date])) == [
        %{type: :on_date, days: nil, date: ~D[2026-06-03]}
      ]
    end

    test "it creates an activity when due date is updated", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      before_count = count_activities(ctx.project.id, "task_due_date_updating")

      due_date = %{
        date: "2026-06-01",
        date_type: "day",
        value: "Jun 1, 2026"
      }

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_due_date], %{
        task_id: Paths.task_id(ctx.task),
        due_date: due_date,
        type: "project"
      })

      after_count = count_activities(ctx.project.id, "task_due_date_updating")
      assert after_count == before_count + 1
    end

    test "it notifies assignee", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      ctx = Factory.add_task_assignee(ctx, :assignee, :task, :new_champion)
      action = "task_due_date_updating"

      assert notifications_count(action: action) == 0

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_due_date], %{
        task_id: Paths.task_id(ctx.task),
        due_date: %{ date: "2026-06-01", date_type: "day", value: "Jun 1, 2026" },
        type: "project"
      })

      assert notifications_count(action: action) == 1

      activity = get_activity(task: ctx.task, action: action)
      notification = fetch_notification(activity.id)

      assert notification.person_id == ctx.new_champion.id
    end

    test "it notifies every assignee", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:first_assignee, :engineering)
        |> Factory.add_space_member(:second_assignee, :engineering)
        |> Factory.add_task_assignee(:first_task_assignee, :task, :first_assignee)
        |> Factory.add_task_assignee(:second_task_assignee, :task, :second_assignee)
        |> Factory.log_in_person(:creator)

      action = "task_due_date_updating"

      assert notifications_count(action: action) == 0

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_due_date], %{
        task_id: Paths.task_id(ctx.task),
        due_date: %{ date: "2026-06-01", date_type: "day", value: "Jun 1, 2026" },
        type: "project"
      })

      activity = get_activity(task: ctx.task, action: action)
      notifications = fetch_notifications(activity.id, action: action)

      assert notifications_count(action: action) == 2
      assert Enum.all?(notifications, & &1.should_send_email)
      assert MapSet.new(Enum.map(notifications, & &1.person_id)) == MapSet.new([ctx.first_assignee.id, ctx.second_assignee.id])
    end

    test "it updates a space task due date", ctx do
      ctx =
        ctx
        |> Factory.create_space_task(:space_task, :engineering)
        |> Factory.log_in_person(:creator)

      due_date = %{
        date: "2026-06-01",
        date_type: "day",
        value: "Jun 1, 2026"
      }

      assert {200, res} = mutation(ctx.conn, [:tasks, :update_due_date], %{
        task_id: Paths.task_id(ctx.space_task),
        due_date: due_date,
        type: "space"
      })

      assert res.task.due_date == with_typename(due_date, "contextual_date")

      updated_task = Operately.Repo.reload(ctx.space_task)
      # Convert struct to map for comparison
      normalized_due_date = %{
        "date" => updated_task.due_date.date |> Date.to_iso8601(),
        "date_type" => updated_task.due_date.date_type |> Atom.to_string(),
        "value" => updated_task.due_date.value
      }
      assert normalized_due_date == %{
        "date" => due_date.date,
        "date_type" => due_date.date_type,
        "value" => due_date.value
      }
    end
  end

  describe "update task reminders" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:tasks, :update_reminders], %{})
    end

    test "it updates task reminders", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_due_date], %{
        task_id: Paths.task_id(ctx.task),
        due_date: %{date: "2026-06-01", date_type: "day", value: "Jun 1, 2026"},
        type: "project"
      })

      reminders = [
        %{type: "before_due", days: 3, date: nil},
        %{type: "due_day", days: nil, date: nil},
        %{type: "overdue", days: nil, date: nil},
        %{type: "on_date", days: nil, date: "2026-06-03"}
      ]

      assert {200, res} = mutation(ctx.conn, [:tasks, :update_reminders], %{
        task_id: Paths.task_id(ctx.task),
        reminders: reminders,
        type: "project"
      })

      assert res.task.reminders == with_typename(reminders, "task_reminder")

      updated_task = Operately.Repo.reload(ctx.task)

      assert Enum.map(updated_task.reminders, &Map.take(Map.from_struct(&1), [:type, :days, :date])) == [
        %{type: :before_due, days: 3, date: nil},
        %{type: :due_day, days: nil, date: nil},
        %{type: :overdue, days: nil, date: nil},
        %{type: :on_date, days: nil, date: ~D[2026-06-03]}
      ]
    end

    test "it rejects zero day before-due reminders", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :update_reminders], %{
        task_id: Paths.task_id(ctx.task),
        reminders: [
          %{type: "before_due", days: 0}
        ],
        type: "project"
      })

      assert res.message == "Invalid reminders"
    end

    test "it rejects due-relative reminders without a task due date", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_due_date], %{
        task_id: Paths.task_id(ctx.task),
        due_date: nil,
        type: "project"
      })

      assert {400, res} = mutation(ctx.conn, [:tasks, :update_reminders], %{
        task_id: Paths.task_id(ctx.task),
        reminders: [
          %{type: "before_due", days: 1, date: nil}
        ],
        type: "project"
      })

      assert res.message == "Invalid reminders"
    end

    test "it rejects on-date reminders without a date", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :update_reminders], %{
        task_id: Paths.task_id(ctx.task),
        reminders: [
          %{type: "on_date", date: nil}
        ],
        type: "project"
      })

      assert res.message == "Invalid reminders"
    end
  end

  describe "update task assignee" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:tasks, :update_assignee], %{})
    end

    test "it requires a task_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :update_assignee], %{
        assignee_id: Paths.person_id(ctx.creator),
        type: "project"
      })
      assert res.message == "Missing required fields: task_id"
    end

    test "it requires a type", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :update_assignee], %{
        task_id: Paths.task_id(ctx.task),
        assignee_id: Paths.person_id(ctx.creator)
      })
      assert res.message == "Missing required fields: type"
    end

    test "it assigns a person to a task", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :update_assignee], %{
        task_id: Paths.task_id(ctx.task),
        assignee_id: Paths.person_id(ctx.creator),
        type: "project"
      })

      # Verify response
      assert length(res.task.assignees) == 1
      assert hd(res.task.assignees).id == Paths.person_id(ctx.creator)

      # Verify database update
      updated_task = Operately.Repo.reload(ctx.task)
      updated_task = Operately.Repo.preload(updated_task, :assigned_people)
      assert length(updated_task.assigned_people) == 1
      assert hd(updated_task.assigned_people).id == ctx.creator.id

      assignee = Operately.Repo.get_by!(Operately.Tasks.Assignee, task_id: ctx.task.id, person_id: ctx.creator.id)
      assert assignee.inserted_at
    end

    test "it assigns multiple people to a task", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:space_member, :engineering)
        |> Factory.log_in_person(:creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :update_assignee], %{
        task_id: Paths.task_id(ctx.task),
        assignee_ids: [Paths.person_id(ctx.creator), Paths.person_id(ctx.space_member)],
        type: "project"
      })

      assignee_ids = Enum.map(res.task.assignees, & &1.id)

      assert Paths.person_id(ctx.creator) in assignee_ids
      assert Paths.person_id(ctx.space_member) in assignee_ids

      updated_task = Operately.Repo.reload(ctx.task) |> Operately.Repo.preload(:assigned_people)
      db_assignee_ids = Enum.map(updated_task.assigned_people, & &1.id)

      assert ctx.creator.id in db_assignee_ids
      assert ctx.space_member.id in db_assignee_ids
    end

    test "it preserves assignment timestamps for unchanged assignees", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:first_assignee, :engineering)
        |> Factory.add_space_member(:second_assignee, :engineering)
        |> Factory.log_in_person(:creator)

      old_inserted_at = ~N[2024-01-01 12:00:00]

      first_assignee =
        Operately.Tasks.Assignee.changeset(%{
          task_id: ctx.task.id,
          person_id: ctx.first_assignee.id
        })
        |> Operately.Repo.insert!()

      Operately.Repo.update_all(
        from(a in Operately.Tasks.Assignee, where: a.id == ^first_assignee.id),
        set: [inserted_at: old_inserted_at]
      )

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_assignee], %{
        task_id: Paths.task_id(ctx.task),
        assignee_ids: [Paths.person_id(ctx.first_assignee), Paths.person_id(ctx.second_assignee)],
        type: "project"
      })

      first_assignee = Operately.Repo.get_by!(Operately.Tasks.Assignee, task_id: ctx.task.id, person_id: ctx.first_assignee.id)
      second_assignee = Operately.Repo.get_by!(Operately.Tasks.Assignee, task_id: ctx.task.id, person_id: ctx.second_assignee.id)

      assert first_assignee.inserted_at == old_inserted_at
      assert second_assignee.inserted_at != old_inserted_at

      {_, queries} =
        update_assignee_and_capture_queries(ctx.conn, %{
          task_id: Paths.task_id(ctx.task),
          assignee_ids: [Paths.person_id(ctx.first_assignee), Paths.person_id(ctx.second_assignee)],
          type: "project"
        })

      assert_assignee_delete(queries, 0)
      assert Repo.reload!(first_assignee) == first_assignee
      assert Repo.reload!(second_assignee) == second_assignee

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_assignee], %{
        task_id: Paths.task_id(ctx.task),
        assignee_ids: [Paths.person_id(ctx.second_assignee)],
        type: "project"
      })

      assert Repo.get_by(Operately.Tasks.Assignee, task_id: ctx.task.id, person_id: ctx.first_assignee.id) == nil

      second_assignee = Operately.Repo.get_by!(Operately.Tasks.Assignee, task_id: ctx.task.id, person_id: ctx.second_assignee.id)
      assert second_assignee.inserted_at != old_inserted_at

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_assignee], %{
        task_id: Paths.task_id(ctx.task),
        assignee_ids: [Paths.person_id(ctx.first_assignee)],
        type: "project"
      })

      readded_assignee = Operately.Repo.get_by!(Operately.Tasks.Assignee, task_id: ctx.task.id, person_id: ctx.first_assignee.id)
      assert readded_assignee.inserted_at != old_inserted_at
    end

    test "it can remove an assignee", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      # First assign someone
      {:ok, _} = Operately.Tasks.Assignee.changeset(%{
        task_id: ctx.task.id,
        person_id: ctx.creator.id
      }) |> Operately.Repo.insert()

      # Verify assignment
      task = Operately.Repo.reload(ctx.task)
      task = Operately.Repo.preload(task, :assigned_people)
      assert length(task.assigned_people) == 1

      # Then remove assignee
      {res, queries} =
        update_assignee_and_capture_queries(ctx.conn, %{
          task_id: Paths.task_id(ctx.task),
          assignee_id: nil,
          type: "project"
        })

      assert_assignee_delete(queries, 1)

      # Verify response
      assert res.task.assignees == []

      # Verify database update
      updated_task = Operately.Repo.reload(ctx.task)
      updated_task = Operately.Repo.preload(updated_task, :assigned_people)
      assert updated_task.assigned_people == []
    end

    test "it removes obsolete assignments in one delete and preserves retained rows", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:another_assignee, :engineering)
        |> Factory.add_project_task(:other_task, :milestone)
        |> Factory.add_task_assignee(:retained_assignment, :task, :creator)
        |> Factory.add_task_assignee(:removed_assignment, :task, :new_champion)
        |> Factory.add_task_assignee(:another_removed_assignment, :task, :another_assignee)
        |> Factory.add_task_assignee(:other_assignment, :other_task, :new_champion)
        |> Factory.log_in_person(:creator)

      Repo.insert!(%Operately.Tasks.Assignee{task_id: ctx.task.id, person_id: nil})

      {res, queries} =
        update_assignee_and_capture_queries(ctx.conn, %{
          task_id: Paths.task_id(ctx.task),
          assignee_ids: [Paths.person_id(ctx.creator)],
          type: "project"
        })

      assert Enum.map(res.task.assignees, & &1.id) == [Paths.person_id(ctx.creator)]
      assert Enum.map(Operately.Tasks.list_task_assignees(ctx.task), & &1.id) == [ctx.retained_assignment.id]
      assert Repo.reload!(ctx.other_assignment) == ctx.other_assignment
      assert_assignee_delete(queries, 3)
    end

    test "it clears all assignments from a space task in one delete", ctx do
      ctx =
        ctx
        |> Factory.create_space_task(:space_task, :engineering)
        |> Factory.add_task_assignee(:first_assignment, :space_task, :creator)
        |> Factory.add_task_assignee(:second_assignment, :space_task, :new_champion)
        |> Factory.log_in_person(:creator)

      {res, queries} =
        update_assignee_and_capture_queries(ctx.conn, %{
          task_id: Paths.task_id(ctx.space_task),
          assignee_ids: [],
          type: "space"
        })

      assert res.task.assignees == []
      assert Operately.Tasks.list_task_assignees(ctx.space_task) == []
      assert_assignee_delete(queries, 2)
    end

    test "it creates an activity when assignee is updated", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      before_count = count_activities(ctx.project.id, "task_assignee_updating")

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_assignee], %{
        task_id: Paths.task_id(ctx.task),
        assignee_id: Paths.person_id(ctx.creator),
        type: "project"
      })

      after_count = count_activities(ctx.project.id, "task_assignee_updating")
      assert after_count == before_count + 1
    end

    test "it records only added assignees in legacy activity content", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:space_member, :engineering)
        |> Factory.log_in_person(:creator)

      {:ok, _} =
        Operately.Tasks.Assignee.changeset(%{
          task_id: ctx.task.id,
          person_id: ctx.creator.id
        })
        |> Operately.Repo.insert()

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_assignee], %{
        task_id: Paths.task_id(ctx.task),
        assignee_ids: [Paths.person_id(ctx.creator), Paths.person_id(ctx.space_member)],
        type: "project"
      })

      activity = get_activity(ctx.task.id, "task_assignee_updating")

      assert activity.content["old_assignee_id"] == nil
      assert activity.content["new_assignee_id"] == ctx.space_member.id
      assert activity.content["added_assignee_ids"] == [ctx.space_member.id]
      assert activity.content["removed_assignee_ids"] == []
      assert MapSet.new(activity.content["old_assignee_ids"]) == MapSet.new([ctx.creator.id])
      assert MapSet.new(activity.content["new_assignee_ids"]) == MapSet.new([ctx.creator.id, ctx.space_member.id])
    end

    test "it records only removed assignees in legacy activity content", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:space_member, :engineering)
        |> Factory.log_in_person(:creator)

      {:ok, _} =
        Operately.Tasks.Assignee.changeset(%{
          task_id: ctx.task.id,
          person_id: ctx.creator.id
        })
        |> Operately.Repo.insert()

      {:ok, _} =
        Operately.Tasks.Assignee.changeset(%{
          task_id: ctx.task.id,
          person_id: ctx.space_member.id
        })
        |> Operately.Repo.insert()

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_assignee], %{
        task_id: Paths.task_id(ctx.task),
        assignee_ids: [Paths.person_id(ctx.creator)],
        type: "project"
      })

      activity = get_activity(ctx.task.id, "task_assignee_updating")

      assert activity.content["old_assignee_id"] == ctx.space_member.id
      assert activity.content["new_assignee_id"] == nil
      assert activity.content["added_assignee_ids"] == []
      assert activity.content["removed_assignee_ids"] == [ctx.space_member.id]
      assert MapSet.new(activity.content["old_assignee_ids"]) == MapSet.new([ctx.creator.id, ctx.space_member.id])
      assert MapSet.new(activity.content["new_assignee_ids"]) == MapSet.new([ctx.creator.id])
    end

    test "it notifies only changed assignees", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:space_member, :engineering)
        |> Factory.add_space_member(:unchanged_assignee, :engineering)
        |> Factory.log_in_person(:creator)

      {:ok, _} =
        Operately.Tasks.Assignee.changeset(%{
          task_id: ctx.task.id,
          person_id: ctx.unchanged_assignee.id
        })
        |> Operately.Repo.insert()

      {200, _} = Oban.Testing.with_testing_mode(:manual, fn ->
        mutation(ctx.conn, [:tasks, :update_assignee], %{
          task_id: Paths.task_id(ctx.task),
          assignee_ids: [Paths.person_id(ctx.unchanged_assignee), Paths.person_id(ctx.space_member)],
          type: "project"
        })
      end)

      activity = get_activity(ctx.task.id, "task_assignee_updating")

      assert 0 == notifications_count(action: "task_assignee_updating")

      dispatch_activity_notifications(activity.id)
      notifications = fetch_notifications(activity.id, action: "task_assignee_updating")

      assert 1 == notifications_count(action: "task_assignee_updating")
      assert hd(notifications).person_id == ctx.space_member.id
    end

    test "it notifies every added assignee", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:first_assignee, :engineering)
        |> Factory.add_space_member(:second_assignee, :engineering)
        |> Factory.log_in_person(:creator)

      {200, _} = Oban.Testing.with_testing_mode(:manual, fn ->
        mutation(ctx.conn, [:tasks, :update_assignee], %{
          task_id: Paths.task_id(ctx.task),
          assignee_ids: [Paths.person_id(ctx.first_assignee), Paths.person_id(ctx.second_assignee)],
          type: "project"
        })
      end)

      activity = get_activity(ctx.task.id, "task_assignee_updating")

      assert 0 == notifications_count(action: "task_assignee_updating")

      dispatch_activity_notifications(activity.id)
      notifications = fetch_notifications(activity.id, action: "task_assignee_updating")

      assert 2 == notifications_count(action: "task_assignee_updating")
      assert Enum.all?(notifications, & &1.should_send_email)
      assert MapSet.new(Enum.map(notifications, & &1.person_id)) == MapSet.new([ctx.first_assignee.id, ctx.second_assignee.id])
    end

    test "it notifies removed assignees", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:space_member, :engineering)
        |> Factory.log_in_person(:creator)

      {:ok, _} =
        Operately.Tasks.Assignee.changeset(%{
          task_id: ctx.task.id,
          person_id: ctx.space_member.id
        })
        |> Operately.Repo.insert()

      {200, _} = Oban.Testing.with_testing_mode(:manual, fn ->
        mutation(ctx.conn, [:tasks, :update_assignee], %{
          task_id: Paths.task_id(ctx.task),
          assignee_ids: [],
          type: "project"
        })
      end)

      activity = get_activity(ctx.task.id, "task_assignee_updating")

      assert 0 == notifications_count(action: "task_assignee_updating")

      dispatch_activity_notifications(activity.id)
      notifications = fetch_notifications(activity.id, action: "task_assignee_updating")

      assert 1 == notifications_count(action: "task_assignee_updating")
      assert hd(notifications).person_id == ctx.space_member.id
    end

    test "it adds a contributor when assigning a space member", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:space_member, :engineering)
        |> Factory.log_in_person(:creator)

      refute Operately.Repo.get_by(Contributor, project_id: ctx.project.id, person_id: ctx.space_member.id)

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_assignee], %{
        task_id: Paths.task_id(ctx.task),
        assignee_id: Paths.person_id(ctx.space_member),
        type: "project"
      })

      contributor = Operately.Repo.get_by(Contributor, project_id: ctx.project.id, person_id: ctx.space_member.id)

      assert contributor
      assert contributor.responsibility == "contributor"
      assert contributor.role == :contributor
    end

    test "it creates a subscription for the assignee to the task", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:space_member, :engineering)
        |> Factory.log_in_person(:creator)

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_assignee], %{
        task_id: Paths.task_id(ctx.task),
        assignee_id: Paths.person_id(ctx.space_member),
        type: "project"
      })

      task = Operately.Repo.reload(ctx.task)

      # Verify subscription was created for the assignee on the task's subscription list
      assert {:ok, subscription} = Operately.Notifications.Subscription.get(:system, subscription_list_id: task.subscription_list_id, person_id: ctx.space_member.id)
      assert subscription.type == :invited
      assert subscription.canceled == false
    end

    test "it creates a subscription for the new contributor when updating assignee", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:space_member, :engineering)
        |> Factory.log_in_person(:creator)

      # Verify the space member is not a contributor yet
      refute Operately.Repo.get_by(Contributor, project_id: ctx.project.id, person_id: ctx.space_member.id)

      # Verify no subscription exists
      project = Operately.Repo.preload(ctx.project, :subscription_list)
      assert {:error, :not_found} = Operately.Notifications.Subscription.get(:system, subscription_list_id: project.subscription_list_id, person_id: ctx.space_member.id)

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_assignee], %{
        task_id: Paths.task_id(ctx.task),
        assignee_id: Paths.person_id(ctx.space_member),
        type: "project"
      })

      # Verify subscription was created
      assert {:ok, subscription} = Operately.Notifications.Subscription.get(:system, subscription_list_id: project.subscription_list_id, person_id: ctx.space_member.id)
      assert subscription.type == :invited
      assert subscription.canceled == false
    end

    test "it assigns a person to a space task", ctx do
      ctx =
        ctx
        |> Factory.create_space_task(:space_task, :engineering)
        |> Factory.log_in_person(:creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :update_assignee], %{
        task_id: Paths.task_id(ctx.space_task),
        assignee_id: Paths.person_id(ctx.creator),
        type: "space"
      })

      # Verify response
      assert length(res.task.assignees) == 1
      assert hd(res.task.assignees).id == Paths.person_id(ctx.creator)

      # Verify database update
      updated_task = Operately.Repo.reload(ctx.space_task)
      updated_task = Operately.Repo.preload(updated_task, :assigned_people)
      assert length(updated_task.assigned_people) == 1
      assert hd(updated_task.assigned_people).id == ctx.creator.id
    end

    test "it creates an activity when assignee is updated on a space task", ctx do
      ctx =
        ctx
        |> Factory.create_space_task(:space_task, :engineering)
        |> Factory.log_in_person(:creator)

      before_count = count_space_activities(ctx.engineering.id, "task_assignee_updating")

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_assignee], %{
        task_id: Paths.task_id(ctx.space_task),
        assignee_id: Paths.person_id(ctx.creator),
        type: "space"
      })

      after_count = count_space_activities(ctx.engineering.id, "task_assignee_updating")
      activity = get_activity(task: ctx.space_task, action: "task_assignee_updating")

      assert after_count == before_count + 1
      assert activity.content["space_id"] == ctx.engineering.id
      assert activity.content["project_id"] == nil
      assert activity.content["new_assignee_id"] == ctx.creator.id
    end
  end

  describe "update task milestone" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:tasks, :update_milestone_and_ordering], %{})
    end

    test "it requires a task_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :update_milestone_and_ordering], %{
        milestone_id: Paths.milestone_id(ctx.milestone),
        index: 0
      })
      assert res.message == "Missing required fields: task_id"
    end

    test "it requires an index", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :update_milestone_and_ordering], %{
        task_id: Paths.task_id(ctx.task),
        milestone_id: Paths.milestone_id(ctx.milestone)
      })
      assert res.message == "Missing required fields: index"
    end

    test "it rejects a negative index", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :update_milestone_and_ordering], %{
        task_id: Paths.task_id(ctx.task),
        milestone_id: Paths.milestone_id(ctx.milestone),
        index: -1
      })
      assert res.message == "Task index must be zero or greater"
    end

    test "it updates a task milestone and ordering states", ctx do
      ctx =
        ctx
        |> Factory.add_project_task(:task2, :milestone)
        |> Factory.add_project_milestone(:milestone2, :project)
        |> Factory.log_in_person(:creator)

      # Moving task from milestone to milestone2
      assert {200, _} = mutation(ctx.conn, [:tasks, :update_milestone_and_ordering], %{
        task_id: Paths.task_id(ctx.task),
        milestone_id: Paths.milestone_id(ctx.milestone2),
        index: 0
      })

      updated_task = Operately.Repo.reload(ctx.task)
      assert updated_task.milestone_id == ctx.milestone2.id

      # Verify ordering states were updated
      updated_milestone = Operately.Repo.reload(ctx.milestone)
      updated_milestone2 = Operately.Repo.reload(ctx.milestone2)

      assert updated_milestone.tasks_ordering_state == [Paths.task_id(ctx.task2)]
      assert updated_milestone2.tasks_ordering_state == [Paths.task_id(ctx.task)]
    end

    test "it can remove a milestone", ctx do
      ctx =
        ctx
        |> Factory.add_project_task(:task2, :milestone)
        |> Factory.log_in_person(:creator)

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_milestone_and_ordering], %{
        task_id: Paths.task_id(ctx.task),
        milestone_id: nil,
        index: 0
      })

      updated_task = Operately.Repo.reload(ctx.task)
      refute updated_task.milestone_id

      # Verify ordering state was updated to remove the task
      updated_milestone = Operately.Repo.reload(ctx.milestone)
      assert updated_milestone.tasks_ordering_state == [Paths.task_id(ctx.task2)]
    end

    test "it creates an activity when milestone is updated", ctx do
      ctx =
        ctx
        |> Factory.add_project_milestone(:milestone2, :project)
        |> Factory.log_in_person(:creator)

      before_count = count_activities(ctx.project.id, "task_milestone_updating")

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_milestone_and_ordering], %{
        task_id: Paths.task_id(ctx.task),
        milestone_id: Paths.milestone_id(ctx.milestone2),
        index: 0
      })

      after_count = count_activities(ctx.project.id, "task_milestone_updating")
      assert after_count == before_count + 1
    end

    test "it does not create an activity when milestone stays the same", ctx do
      ctx =
        ctx
        |> Factory.add_project_task(:task2, :milestone)
        |> Factory.log_in_person(:creator)

      before_count = count_activities(ctx.project.id, "task_milestone_updating")

      # Task stays in same milestone, only ordering changes
      assert {200, _} = mutation(ctx.conn, [:tasks, :update_milestone_and_ordering], %{
        task_id: Paths.task_id(ctx.task),
        milestone_id: Paths.milestone_id(ctx.milestone),  # Same milestone
        index: 1
      })

      after_count = count_activities(ctx.project.id, "task_milestone_updating")
      assert after_count == before_count  # No new activity created
    end

    test "it can't update to a milestone from a different project", ctx do
      ctx =
        ctx
        |> Factory.add_project(:project2, :engineering)
        |> Factory.add_project_milestone(:milestone2, :project2)
        |> Factory.log_in_person(:creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :update_milestone_and_ordering], %{
        task_id: Paths.task_id(ctx.task),
        milestone_id: Paths.milestone_id(ctx.milestone2),
        index: 0
      })

      assert res.message == "Milestone must belong to the same project as the task"
    end

    test "it updates only ordering state when milestone doesn't change", ctx do
      ctx =
        ctx
        |> Factory.add_project_task(:task2, :milestone)
        |> Factory.add_project_task(:task3, :milestone)
        |> Factory.log_in_person(:creator)

      set_ordering(ctx.milestone, [ctx.task, ctx.task2, ctx.task3])

      # Task stays in same milestone, but ordering changes
      assert {200, _} = mutation(ctx.conn, [:tasks, :update_milestone_and_ordering], %{
        task_id: Paths.task_id(ctx.task),
        milestone_id: Paths.milestone_id(ctx.milestone),  # Same milestone
        index: 1
      })

      updated_task = Operately.Repo.reload(ctx.task)
      assert updated_task.milestone_id == ctx.milestone.id

      # Verify ordering state was updated
      updated_milestone = Operately.Repo.reload(ctx.milestone)
      assert updated_milestone.tasks_ordering_state == [Paths.task_id(ctx.task2), Paths.task_id(ctx.task), Paths.task_id(ctx.task3)]
    end

    test "it updates ordering states for both milestones when task changes milestone", ctx do
      ctx =
        ctx
        |> Factory.add_project_task(:task2, :milestone)
        |> Factory.add_project_task(:task3, :milestone)
        |> Factory.add_project_milestone(:milestone2, :project)
        |> Factory.add_project_task(:task4, :milestone2)
        |> Factory.log_in_person(:creator)

      set_ordering(ctx.milestone, [ctx.task, ctx.task2, ctx.task3])
      set_ordering(ctx.milestone2, [ctx.task4])

      # Task moves from milestone to milestone2, affecting both ordering states
      assert {200, _} = mutation(ctx.conn, [:tasks, :update_milestone_and_ordering], %{
        task_id: Paths.task_id(ctx.task),
        milestone_id: Paths.milestone_id(ctx.milestone2),
        index: 0
      })

      updated_task = Operately.Repo.reload(ctx.task)
      assert updated_task.milestone_id == ctx.milestone2.id

      # Verify both milestone ordering states were updated
      updated_milestone = Operately.Repo.reload(ctx.milestone)
      updated_milestone2 = Operately.Repo.reload(ctx.milestone2)

      assert updated_milestone.tasks_ordering_state == [Paths.task_id(ctx.task2), Paths.task_id(ctx.task3)]
      assert updated_milestone2.tasks_ordering_state == [Paths.task_id(ctx.task), Paths.task_id(ctx.task4)]
    end

    test "it filters out completed and canceled tasks from ordering state", ctx do
      ctx =
        ctx
        |> Factory.add_project_task(:task2, :milestone)
        |> Factory.add_project_task(:task3, :milestone, status: "done")
        |> Factory.add_project_task(:task4, :milestone, status: "canceled")
        |> Factory.add_project_milestone(:milestone2, :project)
        |> Factory.log_in_person(:creator)

      # Move task to another milestone; closed tasks are omitted from list order
      assert {200, res} = mutation(ctx.conn, [:tasks, :update_milestone_and_ordering], %{
        task_id: Paths.task_id(ctx.task),
        milestone_id: Paths.milestone_id(ctx.milestone2),
        index: 0
      })

      # Verify returned updated_milestones in the API response
      assert length(res.updated_milestones) == 2

      milestone1_response = Enum.find(res.updated_milestones, fn m -> m.id == Paths.milestone_id(ctx.milestone) end)
      milestone2_response = Enum.find(res.updated_milestones, fn m -> m.id == Paths.milestone_id(ctx.milestone2) end)

      # Check that response milestones have the filtered ordering states
      assert milestone1_response.tasks_ordering_state == [Paths.task_id(ctx.task2)]
      assert milestone2_response.tasks_ordering_state == [Paths.task_id(ctx.task)]

      # Verify database state
      updated_milestone = Operately.Repo.reload(ctx.milestone)
      updated_milestone2 = Operately.Repo.reload(ctx.milestone2)

      assert updated_milestone.tasks_ordering_state == [Paths.task_id(ctx.task2)]
      assert updated_milestone2.tasks_ordering_state == [Paths.task_id(ctx.task)]
    end

    test "it filters out tasks that belong to another milestone", ctx do
      ctx =
        ctx
        |> Factory.add_project_task(:task2, :milestone)
        |> Factory.add_project_milestone(:milestone2, :project)
        |> Factory.add_project_task(:task3, :milestone2)
        |> Factory.log_in_person(:creator)

      set_ordering(ctx.milestone, [ctx.task, ctx.task2])

      # Reorder in place; tasks from another milestone stay out of this list
      assert {200, res} = mutation(ctx.conn, [:tasks, :update_milestone_and_ordering], %{
        task_id: Paths.task_id(ctx.task),
        milestone_id: Paths.milestone_id(ctx.milestone),  # Same milestone
        index: 0
      })

      # Verify the updated_milestones in the API response
      assert length(res.updated_milestones) == 1
      milestone_response = hd(res.updated_milestones)
      assert milestone_response.id == Paths.milestone_id(ctx.milestone)

      # Verify the task from the other milestone was filtered out in the response
      assert milestone_response.tasks_ordering_state == [Paths.task_id(ctx.task), Paths.task_id(ctx.task2)]

      # Verify database state
      updated_milestone = Operately.Repo.reload(ctx.milestone)
      assert updated_milestone.tasks_ordering_state == [Paths.task_id(ctx.task), Paths.task_id(ctx.task2)]
    end
  end

  describe "update milestone" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:tasks, :update_milestone], %{})
    end

    test "it requires a task_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :update_milestone], %{
        milestone_id: Paths.milestone_id(ctx.milestone)
      })
      assert res.message == "Missing required fields: task_id"
    end

    test "it updates a task milestone", ctx do
      ctx =
        ctx
        |> Factory.add_project_milestone(:milestone2, :project)
        |> Factory.log_in_person(:creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :update_milestone], %{
        task_id: Paths.task_id(ctx.task),
        milestone_id: Paths.milestone_id(ctx.milestone2)
      })

      # Verify response
      assert res.task.milestone.id == Paths.milestone_id(ctx.milestone2)

      # Verify database update
      updated_task = Operately.Repo.reload(ctx.task)
      assert updated_task.milestone_id == ctx.milestone2.id
    end

    test "it can remove a milestone", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :update_milestone], %{
        task_id: Paths.task_id(ctx.task),
        milestone_id: nil
      })

      # Verify response
      assert res.task.milestone == nil

      # Verify database update
      updated_task = Operately.Repo.reload(ctx.task)
      assert updated_task.milestone_id == nil
    end

    test "it creates an activity when milestone is updated", ctx do
      ctx =
        ctx
        |> Factory.add_project_milestone(:milestone2, :project)
        |> Factory.log_in_person(:creator)

      before_count = count_activities(ctx.project.id, "task_milestone_updating")

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_milestone], %{
        task_id: Paths.task_id(ctx.task),
        milestone_id: Paths.milestone_id(ctx.milestone2)
      })

      after_count = count_activities(ctx.project.id, "task_milestone_updating")
      assert after_count == before_count + 1
    end

    test "it can't update to a milestone from a different project", ctx do
      ctx =
        ctx
        |> Factory.add_project(:project2, :engineering)
        |> Factory.add_project_milestone(:milestone2, :project2)
        |> Factory.log_in_person(:creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :update_milestone], %{
        task_id: Paths.task_id(ctx.task),
        milestone_id: Paths.milestone_id(ctx.milestone2)
      })

      assert res.message == "Milestone must belong to the same project as the task"
    end
  end

  describe "update task description" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:tasks, :update_description], %{})
    end

    test "it requires a task_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :update_description], %{
        description: RichText.rich_text("New task description", :as_string),
        type: "project"
      })
      assert res.message == "Missing required fields: task_id"
    end

    test "it requires a description", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :update_description], %{
        task_id: Paths.task_id(ctx.task),
        type: "project"
      })
      assert res.message == "Missing required fields: description"
    end

    test "it requires a type", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :update_description], %{
        task_id: Paths.task_id(ctx.task),
        description: RichText.rich_text("New description", :as_string)
      })
      assert res.message == "Missing required fields: type"
    end

    test "it updates a task description", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      description = RichText.rich_text("Updated task description", :as_string)

      assert {200, res} = mutation(ctx.conn, [:tasks, :update_description], %{
        task_id: Paths.task_id(ctx.task),
        description: description,
        type: "project"
      })

      # Check response
      assert res.task.description == description

      # Check database
      description_map = Jason.decode!(description)
      updated_task = Operately.Repo.reload(ctx.task)

      assert updated_task.description == description_map
    end

    test "it creates an activity when description is updated", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      before_count = count_activities("task_description_change")
      description = RichText.rich_text("Another description update", :as_string)

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_description], %{
        task_id: Paths.task_id(ctx.task),
        description: description,
        type: "project"
      })

      after_count = count_activities("task_description_change")
      assert after_count == before_count + 1
    end

    test "it returns not found for non-existent task", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      description = RichText.rich_text("Description for non-existent task", :as_string)

      assert {404, _} = mutation(ctx.conn, [:tasks, :update_description], %{
        task_id: Ecto.UUID.generate(),
        description: description,
        type: "project"
      })
    end

    test "it returns forbidden for non-project members", ctx do
      ctx =
        ctx
        |> Factory.edit_project_company_members_access(:project, :view_access)
        |> Factory.add_company_member(:member)
        |> Factory.log_in_person(:member)

      description = RichText.rich_text("Forbidden description update", :as_string)

      assert {403, _} = mutation(ctx.conn, [:tasks, :update_description], %{
        task_id: Paths.task_id(ctx.task),
        description: description,
        type: "project"
      })
    end

    test "it updates a space task description", ctx do
      ctx =
        ctx
        |> Factory.create_space_task(:space_task, :engineering)
        |> Factory.log_in_person(:creator)

      description = RichText.rich_text("Updated space task description", :as_string)

      assert {200, res} = mutation(ctx.conn, [:tasks, :update_description], %{
        task_id: Paths.task_id(ctx.space_task),
        description: description,
        type: "space"
      })

      # Check response
      assert res.task.description == description

      # Check database
      description_map = Jason.decode!(description)
      updated_task = Operately.Repo.reload(ctx.space_task)

      assert updated_task.description == description_map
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

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_description], %{
        task_id: Paths.task_id(ctx.task),
        description: description,
        type: "project"
      })

      task = Repo.reload(ctx.task)

      {:ok, subscription} =
        Operately.Notifications.Subscription.get(:system,
          subscription_list_id: task.subscription_list_id,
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

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_description], %{
        task_id: Paths.task_id(ctx.task),
        description: description,
        type: "project"
      })

      task = Repo.reload(ctx.task)

      {:ok, subscription1} =
        Operately.Notifications.Subscription.get(:system,
          subscription_list_id: task.subscription_list_id,
          person_id: ctx.person1.id
        )

      {:ok, subscription2} =
        Operately.Notifications.Subscription.get(:system,
          subscription_list_id: task.subscription_list_id,
          person_id: ctx.person2.id
        )

      assert subscription1.type == :mentioned
      assert subscription2.type == :mentioned
      refute subscription1.canceled
      refute subscription2.canceled
    end

    #
    # Notifications
    #

    test "it only notifies people mentioned in the description, excluding the editor", ctx do
      use Operately.Support.Notifications

      ctx =
        ctx
        |> Factory.add_task_assignee(:assignee, :task, :new_champion)
        |> Factory.add_space_member(:mentioned_person, :engineering)
        |> Factory.log_in_person(:creator)

      description = RichText.rich_text(mentioned_people: [ctx.mentioned_person, ctx.creator])

      {200, _} = Oban.Testing.with_testing_mode(:manual, fn ->
        mutation(ctx.conn, [:tasks, :update_description], %{
          task_id: Paths.task_id(ctx.task),
          description: description,
          type: "project"
        })
      end)

      action = "task_description_change"
      activity = get_activity(ctx.task.id, action)

      assert 0 == notifications_count(action: action)

      dispatch_activity_notifications(activity.id)
      notifications = fetch_notifications(activity.id, action: action)

      assert 1 == notifications_count(action: action)
      assert hd(notifications).person_id == ctx.mentioned_person.id
    end

    test "it notifies mentioned people from the activity snapshot even if their subscription is missing", ctx do
      use Operately.Support.Notifications

      ctx =
        ctx
        |> Factory.add_space_member(:mentioned_person, :engineering)
        |> Factory.log_in_person(:creator)

      description = RichText.rich_text(mentioned_people: [ctx.mentioned_person])

      {200, _} = Oban.Testing.with_testing_mode(:manual, fn ->
        mutation(ctx.conn, [:tasks, :update_description], %{
          task_id: Paths.task_id(ctx.task),
          description: description,
          type: "project"
        })
      end)

      action = "task_description_change"
      activity = get_activity(ctx.task.id, action)

      from(s in Operately.Notifications.Subscription,
        where: s.subscription_list_id == ^ctx.task.subscription_list_id and s.person_id == ^ctx.mentioned_person.id
      )
      |> Repo.delete_all()

      assert 0 == notifications_count(action: action)

      dispatch_activity_notifications(activity.id)
      notifications = fetch_notifications(activity.id, action: action)

      assert 1 == notifications_count(action: action)
      assert hd(notifications).person_id == ctx.mentioned_person.id
    end

    test "it sends notifications to multiple mentioned people", ctx do
      use Operately.Support.Notifications

      ctx =
        ctx
        |> Factory.add_space_member(:person1, :engineering)
        |> Factory.add_space_member(:person2, :engineering)
        |> Factory.log_in_person(:creator)

      description = RichText.rich_text(mentioned_people: [ctx.person1, ctx.person2])

      {200, _} = Oban.Testing.with_testing_mode(:manual, fn ->
        mutation(ctx.conn, [:tasks, :update_description], %{
          task_id: Paths.task_id(ctx.task),
          description: description,
          type: "project"
        })
      end)

      action = "task_description_change"
      activity = get_activity(ctx.task.id, action)

      assert 0 == notifications_count(action: action)

      dispatch_activity_notifications(activity.id)
      notifications = fetch_notifications(activity.id, action: action)

      assert 2 == notifications_count(action: action)

      [ctx.person1, ctx.person2]
      |> Enum.each(fn p ->
        assert Enum.find(notifications, &(&1.person_id == p.id))
      end)
    end

    test "editing text around a mention from space task creation does not notify the person again", ctx do
      original = RichText.rich_text(mentioned_people: [ctx.new_champion]) |> Jason.decode!()
      edited = Map.update!(original, "content", &(&1 ++ RichText.rich_text("More details")["content"]))

      ctx =
        ctx
        |> Factory.create_space_task(:space_task, :engineering, description: original)
        |> Factory.log_in_person(:creator)

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_description], %{
        task_id: Paths.task_id(ctx.space_task),
        description: Jason.encode!(edited),
        type: "space"
      })

      activity = get_activity(task: ctx.space_task, action: "task_description_change")
      assert activity.content["description"] == edited
      assert fetch_notifications(activity.id) == []
    end

    test "each edit only notifies newly mentioned people, even when dispatch is delayed", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:first, :engineering)
        |> Factory.add_space_member(:second, :engineering)
        |> Factory.log_in_person(:creator)

      action = "task_description_change"

      {first_edit, second_edit} =
        Oban.Testing.with_testing_mode(:manual, fn ->
          update_project_task_description(ctx, RichText.rich_text(mentioned_people: [ctx.first]))
          first_edit = get_activity(ctx.task.id, action)

          update_project_task_description(ctx, RichText.rich_text(mentioned_people: [ctx.first, ctx.second]))
          second_edit = get_activity(ctx.task.id, action, except: first_edit.id)

          {first_edit, second_edit}
        end)

      dispatch_activity_notifications(first_edit.id)
      dispatch_activity_notifications(second_edit.id)

      assert Enum.map(fetch_notifications(first_edit.id), & &1.person_id) == [ctx.first.id]
      assert Enum.map(fetch_notifications(second_edit.id), & &1.person_id) == [ctx.second.id]
    end

    test "granting access does not notify an existing mention until it is removed and added again", ctx do
      ctx =
        ctx
        |> Factory.log_in_person(:creator)
        |> Factory.add_company_member(:person)
        |> Factory.add_project(:project, :engineering, company_access_level: Binding.no_access())
        |> Factory.add_project_milestone(:milestone, :project)
        |> Factory.add_project_task(:task, :milestone)

      description = RichText.rich_text(mentioned_people: [ctx.person])
      action = "task_description_change"

      update_project_task_description(ctx, description)
      assert notifications_count(action: action) == 0

      {:ok, _} = Operately.Groups.add_members(ctx.creator, ctx.engineering.id, [
        %{id: ctx.person.id, access_level: Operately.Access.Binding.view_access()}
      ])

      update_project_task_description(ctx, description)
      assert notifications_count(action: action) == 0

      update_project_task_description(ctx, RichText.rich_text("No mentions", :as_string))
      assert notifications_count(action: action) == 0

      update_project_task_description(ctx, description)
      assert notifications_count(action: action) == 1
    end
  end

  defp update_project_task_description(ctx, description) do
    assert {200, _} = mutation(ctx.conn, [:tasks, :update_description], %{
      task_id: Paths.task_id(ctx.task),
      description: description,
      type: "project"
    })
  end

  describe "update task name" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:tasks, :update_name], %{})
    end

    test "it requires a task_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :update_name], %{
        name: "Updated Task Name",
        type: "project"
      })
      assert res.message == "Missing required fields: task_id"
    end

    test "it requires a name", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :update_name], %{
        task_id: Paths.task_id(ctx.task),
        type: "project"
      })
      assert res.message == "Missing required fields: name"
    end

    test "it requires a type", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :update_name], %{
        task_id: Paths.task_id(ctx.task),
        name: "New Name"
      })
      assert res.message == "Missing required fields: type"
    end

    test "it rejects a blank task name without changing the task", ctx do
      ctx =
        ctx
        |> Factory.create_space_task(:space_task, :engineering)
        |> Factory.log_in_person(:creator)

      assert {400, %{details: %{field: "name"}}} = mutation(ctx.conn, [:tasks, :update_name], %{
        task_id: Paths.task_id(ctx.space_task),
        name: "  ",
        type: "space"
      })

      assert Repo.reload!(ctx.space_task).name == ctx.space_task.name
    end

    test "the external API returns the task name validation error", ctx do
      ctx = Factory.add_api_token(ctx, :write_token, :creator, read_only: false)

      assert {400, %{details: %{field: "name"}}} = external_mutation(ctx.conn, ctx.write_token, "tasks/update_name", %{
        task_id: Paths.task_id(ctx.task),
        name: "",
        type: "project"
      })
    end

    test "it updates a task name", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :update_name], %{
        task_id: Paths.task_id(ctx.task),
        name: "Updated Task Name",
        type: "project"
      })

      # Check response
      assert res.task.name == "Updated Task Name"

      # Check database
      updated_task = Operately.Repo.reload(ctx.task)
      assert updated_task.name == "Updated Task Name"
    end

    test "it creates an activity when name is updated", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      before_count = count_activities(ctx.project.id, "task_name_updating")

      assert {200, _} = mutation(ctx.conn, [:tasks, :update_name], %{
        task_id: Paths.task_id(ctx.task),
        name: "Activity Test Name",
        type: "project"
      })

      after_count = count_activities(ctx.project.id, "task_name_updating")
      assert after_count == before_count + 1
    end

    test "it returns not found for non-existent task", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {404, _} = mutation(ctx.conn, [:tasks, :update_name], %{
        task_id: Ecto.UUID.generate(),
        name: "Name for non-existent task",
        type: "project"
      })
    end

    test "it returns forbidden for non-project members", ctx do
      ctx =
        ctx
        |> Factory.edit_project_company_members_access(:project, :view_access)
        |> Factory.add_company_member(:member)
        |> Factory.log_in_person(:member)

      assert {403, _} = mutation(ctx.conn, [:tasks, :update_name], %{
        task_id: Paths.task_id(ctx.task),
        name: "Forbidden name update",
        type: "project"
      })
    end

    test "it updates a space task name", ctx do
      ctx =
        ctx
        |> Factory.create_space_task(:space_task, :engineering)
        |> Factory.log_in_person(:creator)

      assert {200, res} = mutation(ctx.conn, [:tasks, :update_name], %{
        task_id: Paths.task_id(ctx.space_task),
        name: "Updated Space Task Name",
        type: "space"
      })

      # Check response
      assert res.task.name == "Updated Space Task Name"

      # Check database
      updated_task = Operately.Repo.reload(ctx.space_task)
      assert updated_task.name == "Updated Space Task Name"
    end
  end

  describe "delete task" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:tasks, :delete], %{})
    end

    test "it requires a task_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :delete], %{
        type: "project"
      })
      assert res.message == "Missing required fields: task_id"
    end

    test "it requires a type", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:tasks, :delete], %{
        task_id: Paths.task_id(ctx.task)
      })
      assert res.message == "Missing required fields: type"
    end

    test "it deletes a task", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      # Verify task exists
      task_id = Paths.task_id(ctx.task)
      {:ok, decoded_id} = OperatelyWeb.Api.Helpers.decode_id(task_id)
      assert Operately.Repo.get(Operately.Tasks.Task, decoded_id) != nil

      assert {200, res} = mutation(ctx.conn, [:tasks, :delete], %{
        task_id: task_id,
        type: "project"
      })

      assert res.success == true

      # Verify task no longer exists
      assert Operately.Repo.get(Operately.Tasks.Task, decoded_id) == nil
    end

    test "it returns not found for non-existent task", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {404, _} = mutation(ctx.conn, [:tasks, :delete], %{
        task_id: Ecto.UUID.generate(),
        type: "project"
      })
    end

    test "it returns forbidden for non-project members", ctx do
      ctx =
        ctx
        |> Factory.edit_project_company_members_access(:project, :view_access)
        |> Factory.add_company_member(:member)
        |> Factory.log_in_person(:member)

      assert {403, _} = mutation(ctx.conn, [:tasks, :delete], %{
        task_id: Paths.task_id(ctx.task),
        type: "project"
      })
    end

    test "it creates an activity when task is deleted", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      before_count = count_activities(ctx.project.id, "task_deleting")

      assert {200, _} = mutation(ctx.conn, [:tasks, :delete], %{
        task_id: Paths.task_id(ctx.task),
        type: "project"
      })

      after_count = count_activities(ctx.project.id, "task_deleting")
      assert after_count == before_count + 1
    end

    test "it deletes a space task", ctx do
      ctx =
        ctx
        |> Factory.create_space_task(:space_task, :engineering)
        |> Factory.log_in_person(:creator)

      # Verify task exists
      task_id = Paths.task_id(ctx.space_task)
      {:ok, decoded_id} = OperatelyWeb.Api.Helpers.decode_id(task_id)
      assert Operately.Repo.get(Operately.Tasks.Task, decoded_id) != nil

      assert {200, res} = mutation(ctx.conn, [:tasks, :delete], %{
        task_id: task_id,
        type: "space"
      })

      assert res.success == true

      # Verify task no longer exists
      assert Operately.Repo.get(Operately.Tasks.Task, decoded_id) == nil
    end
  end

  #
  # Helpers
  #

  import Ecto.Query, only: [from: 2]

  defp update_assignee_and_capture_queries(conn, inputs) do
    handler_id = {__MODULE__, make_ref()}

    :ok = :telemetry.attach(handler_id, [:operately, :repo, :query], &__MODULE__.capture_assignee_query/4, {self(), handler_id})

    try do
      assert {200, res} = mutation(conn, [:tasks, :update_assignee], inputs)
      {res, collect_assignee_queries(handler_id)}
    after
      :telemetry.detach(handler_id)
    end
  end

  def capture_assignee_query(_event, _measurements, metadata, {caller, handler_id}) when self() == caller do
    case metadata do
      %{query: ~s(DELETE FROM "task_assignees") <> _, result: {:ok, %{num_rows: removed_count}}} ->
        send(caller, {handler_id, {:assignee_delete, removed_count}})

      %{query: "SELECT" <> _ = query} ->
        cond do
          String.contains?(query, ~s("task_assignees")) -> send(caller, {handler_id, :assignee_select})
          metadata.source == "tasks" and String.ends_with?(query, "FOR UPDATE") -> send(caller, {handler_id, :task_lock})
          true -> :ok
        end

      _ ->
        :ok
    end
  end

  def capture_assignee_query(_event, _measurements, _metadata, _config), do: :ok

  defp collect_assignee_queries(handler_id) do
    receive do
      {^handler_id, query} -> [query | collect_assignee_queries(handler_id)]
    after
      0 -> []
    end
  end

  defp assert_assignee_delete(queries, removed_count) do
    assert [{:assignee_delete, ^removed_count}] = Enum.filter(queries, &match?({:assignee_delete, _}, &1))
    assert [:task_lock, {:assignee_delete, ^removed_count} | _] = Enum.drop_while(queries, &(&1 != :task_lock))
  end

  defp count_activities(project_id, action) do
    from(a in Operately.Activities.Activity,
      where: a.action == ^action and a.content["project_id"] == ^project_id
    )
    |> Repo.aggregate(:count)
  end

  defp set_ordering(milestone, tasks) do
    milestone
    |> Operately.Projects.Milestone.changeset(%{tasks_ordering_state: Enum.map(tasks, &Paths.task_id/1)})
    |> Repo.update!()
  end

  defp count_space_activities(space_id, action) do
    from(a in Operately.Activities.Activity,
      where: a.action == ^action and a.content["space_id"] == ^space_id
    )
    |> Repo.aggregate(:count)
  end

  defp count_activities(action) do
    from(a in Operately.Activities.Activity, where: a.action == ^action)
    |> Repo.aggregate(:count)
  end

  defp get_activity(task: task, action: action) do
    from(a in Operately.Activities.Activity,
      where: a.action == ^action and a.content["task_id"] == ^task.id
    )
    |> Repo.one()
  end

  defp get_activity(task_id, action, opts \\ []) do
    task_activity_query(task_id, action, Keyword.get(opts, :except))
    |> Repo.one()
  end

  defp task_activity_query(task_id, action, nil) do
    from(a in Operately.Activities.Activity,
      where: a.action == ^action and a.content["task_id"] == ^task_id,
      order_by: [desc: a.inserted_at],
      limit: 1
    )
  end

  defp task_activity_query(task_id, action, except_id) do
    from(a in Operately.Activities.Activity,
      where: a.action == ^action and a.content["task_id"] == ^task_id and a.id != ^except_id,
      order_by: [desc: a.inserted_at],
      limit: 1
    )
  end

  defp flush_emails do
    receive do
      {:email, _email} -> flush_emails()
      {:emails, _emails} -> flush_emails()
    after
      0 -> :ok
    end
  end

end
