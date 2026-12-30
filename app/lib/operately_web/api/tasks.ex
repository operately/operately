defmodule OperatelyWeb.Api.Tasks do
  alias __MODULE__.SharedMultiSteps, as: Steps

  alias Operately.Repo

  defmodule UpdateStatus do
    @moduledoc """
    Updates the status of a task.
    """

    use TurboConnect.Mutation
    use OperatelyWeb.Api.EndpointHelpers

    inputs do
      field :task_id, :id, null: false
      field :status, :task_status, null: true
      field :type, :task_type, null: false
    end

    outputs do
      field :task, :task, null: false
      field :updated_milestone, :milestone, null: true
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_task(inputs.task_id, inputs.type, [:assigned_people])
      |> Steps.check_task_permissions(:can_edit)
      |> Steps.lock_task()
      |> Steps.update_task_status(inputs.status)
      |> Steps.save_activity(:task_status_updating, &build_activity_content/1)
      |> Steps.commit()
      |> Steps.broadcast_project_update()
      |> Steps.broadcast_review_count_update()
      |> Steps.respond(fn changes ->
        %{
          task: OperatelyWeb.Api.Serializer.serialize(changes.updated_task, level: :full),
          updated_milestone: OperatelyWeb.Api.Serializer.serialize(changes[:updated_milestone])
        }
      end)
    end

    defp build_activity_content(changes) do
      original_task = changes.locked_task
      old_status = original_task.task_status && Map.from_struct(original_task.task_status)
      new_status = changes.updated_task.task_status && Map.from_struct(changes.updated_task.task_status)

      base = %{
        milestone_id: changes.task.milestone_id,
        task_id: changes.task.id,
        old_status: old_status,
        new_status: new_status,
        name: changes.task.name
      }

      cond do
        Map.has_key?(changes, :project) and changes.project ->
          Map.merge(%{
            company_id: changes.project.company_id,
            space_id: changes.project.group_id,
            project_id: changes.project.id
          }, base)

        Map.has_key?(changes, :space) and changes.space ->
          Map.merge(%{
            company_id: changes.space.company_id,
            space_id: changes.space.id,
            project_id: nil
          }, base)
      end
    end
  end

  defmodule UpdateDescription do
    @moduledoc """
    Updates the description of a task.
    """

    use TurboConnect.Mutation
    use OperatelyWeb.Api.EndpointHelpers

    alias Operately.Activities.Notifications.MentionedPeople

    inputs do
      field :task_id, :id, null: false
      field :description, :json, null: false
      field :type, :task_type, null: false
    end

    outputs do
      field :task, :task, null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_task(inputs.task_id, inputs.type)
      |> Steps.check_task_permissions(:can_edit)
      |> Steps.update_task_description(inputs.description)
      |> Steps.save_activity(:task_description_change, &build_activity_content/1)
      |> Steps.commit()
      |> Steps.broadcast_project_update()
      |> Steps.respond(fn changes ->
        %{task: OperatelyWeb.Api.Serializer.serialize(changes.updated_task, level: :full)}
      end)
    end

    defp build_activity_content(changes) do
      task = changes.locked_task
      description = changes.updated_task.description
      previous_mentions = MapSet.new(MentionedPeople.ids(task.description))

      base = %{
        milestone_id: task.milestone_id,
        task_id: task.id,
        task_name: task.name,
        has_description: Operately.RichContent.empty?(description),
        description: description,
        added_mention_ids: Enum.reject(MentionedPeople.ids(description), &MapSet.member?(previous_mentions, &1))
      }

      cond do
        Map.has_key?(changes, :project) and changes.project ->
          Map.merge(%{
            company_id: changes.project.company_id,
            space_id: changes.project.group_id,
            project_id: changes.project.id,
            project_name: changes.project.name
          }, base)

        Map.has_key?(changes, :space) and changes.space ->
          Map.merge(%{
            company_id: changes.space.company_id,
            space_id: changes.space.id,
            project_id: nil,
            project_name: nil
          }, base)
      end
    end
  end

  defmodule UpdateName do
    @moduledoc """
    Updates the name of a task.
    """

    use TurboConnect.Mutation
    use OperatelyWeb.Api.EndpointHelpers

    inputs do
      field :task_id, :id, null: false
      field :name, :string, null: false
      field :type, :task_type, null: false
    end

    outputs do
      field :task, :task, null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_task(inputs.task_id, inputs.type)
      |> Steps.check_task_permissions(:can_edit)
      |> Steps.lock_task()
      |> Steps.update_task_name(inputs.name)
      |> Steps.save_activity(:task_name_updating, &build_activity_content/1)
      |> Steps.commit()
      |> Steps.broadcast_project_update()
      |> Steps.respond(fn changes ->
        %{task: OperatelyWeb.Api.Serializer.serialize(changes.updated_task, level: :full)}
      end)
    end

    defp build_activity_content(changes) do
      base = %{
        milestone_id: changes.task.milestone_id,
        task_id: changes.task.id,
        old_name: changes.task.name,
        new_name: changes.updated_task.name
      }

      cond do
        Map.has_key?(changes, :project) and changes.project ->
          Map.merge(%{
            company_id: changes.project.company_id,
            space_id: changes.project.group_id,
            project_id: changes.project.id
          }, base)

        Map.has_key?(changes, :space) and changes.space ->
          Map.merge(%{
            company_id: changes.space.company_id,
            space_id: changes.space.id,
            project_id: nil
          }, base)
      end
    end
  end

  defmodule UpdateDueDate do
    @moduledoc """
    Updates the due date of a task.
    """

    use TurboConnect.Mutation
    use OperatelyWeb.Api.EndpointHelpers

    inputs do
      field :task_id, :id, null: false
      field :due_date, :contextual_date, null: true
      field :type, :task_type, null: false
    end

    outputs do
      field :task, :task, null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_task(inputs.task_id, inputs.type)
      |> Steps.check_task_permissions(:can_edit)
      |> Steps.lock_task()
      |> Steps.update_task_due_date(inputs.due_date)
      |> Steps.save_activity(:task_due_date_updating, &build_activity_content/1)
      |> Steps.commit()
      |> Steps.broadcast_project_update()
      |> Steps.respond(fn changes ->
        %{task: OperatelyWeb.Api.Serializer.serialize(changes.updated_task, level: :full)}
      end)
    end

    defp build_activity_content(changes) do
      base = %{
        milestone_id: changes.task.milestone_id,
        task_id: changes.task.id,
        task_name: changes.task.name,
        old_due_date: changes.task.due_date,
        new_due_date: changes.updated_task.due_date
      }

      cond do
        Map.has_key?(changes, :project) and changes.project ->
          Map.merge(%{
            company_id: changes.project.company_id,
            space_id: changes.project.group_id,
            project_id: changes.project.id
          }, base)

        Map.has_key?(changes, :space) and changes.space ->
          Map.merge(%{
            company_id: changes.space.company_id,
            space_id: changes.space.id,
            project_id: nil
          }, base)
      end
    end
  end

  defmodule UpdateReminders do
    @moduledoc """
    Updates task due date reminder rules.
    """

    use TurboConnect.Mutation
    use OperatelyWeb.Api.EndpointHelpers

    inputs do
      field :task_id, :id, null: false
      field :reminders, list_of(:task_reminder), null: false
      field :type, :task_type, null: false
    end

    outputs do
      field :task, :task, null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_task(inputs.task_id, inputs.type)
      |> Steps.check_task_permissions(:can_edit)
      |> Steps.lock_task()
      |> Steps.update_task_reminders(inputs.reminders)
      |> Steps.commit()
      |> Steps.broadcast_project_update()
      |> Steps.respond(fn changes ->
        %{task: OperatelyWeb.Api.Serializer.serialize(changes.updated_task, level: :full)}
      end)
    end
  end

  defmodule UpdateAssignee do
    @moduledoc """
    Updates the assignee of a task.
    """

    use TurboConnect.Mutation
    use OperatelyWeb.Api.EndpointHelpers

    inputs do
      field :task_id, :id, null: false
      field? :assignee_id, :id, null: true
      field? :assignee_ids, list_of(:id), null: true
      field :type, :task_type, null: false
    end

    outputs do
      field :task, :task, null: false
    end

    def call(conn, inputs) do
      assignee_ids = Steps.assignee_ids(inputs)

      conn
      |> Steps.start_transaction()
      |> Steps.find_task(inputs.task_id, inputs.type, [:assigned_people])
      |> Steps.check_task_permissions(:can_edit)
      |> Steps.lock_task()
      |> Steps.validate_assignees(assignee_ids)
      |> Steps.update_task_assignees(assignee_ids)
      |> Steps.save_activity(:task_assignee_updating, &build_activity_content(inputs, &1))
      |> Steps.commit()
      |> Steps.broadcast_project_update()
      |> Steps.broadcast_review_count_update()
      |> Steps.respond(fn changes ->
        %{task: OperatelyWeb.Api.Serializer.serialize(changes.updated_task, level: :full)}
      end)
    end

    defp build_activity_content(inputs, changes) do
      old_assignee_ids = Enum.map(changes.task.assigned_people || [], & &1.id)
      new_assignee_ids = Steps.assignee_ids(inputs)
      added_assignee_ids = new_assignee_ids -- old_assignee_ids
      removed_assignee_ids = old_assignee_ids -- new_assignee_ids

      base = %{
        milestone_id: changes.task.milestone_id,
        task_id: changes.task.id,
        old_assignee_id: only_changed_assignee_id(removed_assignee_ids),
        new_assignee_id: only_changed_assignee_id(added_assignee_ids),
        old_assignee_ids: old_assignee_ids,
        new_assignee_ids: new_assignee_ids,
        added_assignee_ids: added_assignee_ids,
        removed_assignee_ids: removed_assignee_ids
      }

      cond do
        Map.has_key?(changes, :project) and changes.project ->
          Map.merge(%{
            company_id: changes.project.company_id,
            space_id: changes.project.group_id,
            project_id: changes.project.id
          }, base)

        Map.has_key?(changes, :space) and changes.space ->
          Map.merge(%{
            company_id: changes.space.company_id,
            space_id: changes.space.id,
            project_id: nil
          }, base)
      end
    end

    defp only_changed_assignee_id([id]), do: id
    defp only_changed_assignee_id(_), do: nil
  end

  defmodule UpdateMilestoneAndOrdering do
    @moduledoc """
    Updates the milestone and ordering of a task.
    """

    use TurboConnect.Mutation
    use OperatelyWeb.Api.EndpointHelpers

    inputs do
      field :task_id, :id, null: false
      field :milestone_id, :id, null: true
      field :index, :integer, null: false
    end

    outputs do
      field :task, :task, null: false
      field :updated_milestones, list_of(:milestone), null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_task(inputs.task_id, :project)
      |> Steps.check_task_permissions(:can_edit)
      |> Steps.lock_task()
      |> Steps.update_milestone_and_ordering(inputs.milestone_id, inputs.index)
      |> Steps.commit()
      |> Steps.broadcast_project_update()
      |> Steps.respond(fn changes ->
        %{
          task: OperatelyWeb.Api.Serializer.serialize(changes.updated_task, level: :full),
          updated_milestones: OperatelyWeb.Api.Serializer.serialize(changes.updated_milestones || [])
        }
      end)
    end
  end

  defmodule UpdateMilestone do
    @moduledoc """
    Updates the milestone of a task.
    """

    use TurboConnect.Mutation
    use OperatelyWeb.Api.EndpointHelpers

    inputs do
      field :task_id, :id, null: false
      field :milestone_id, :id, null: true
    end

    outputs do
      field :task, :task, null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_task(inputs.task_id, :project)
      |> Steps.check_task_permissions(:can_edit)
      |> Steps.lock_task()
      |> Steps.validate_milestone_if_changed(inputs.milestone_id)
      |> Steps.update_task_milestone_if_changed(inputs.milestone_id)
      |> Steps.save_activity(:task_milestone_updating, fn changes ->
        %{
          company_id: changes.project.company_id,
          space_id: changes.project.group_id,
          project_id: changes.project.id,
          task_id: changes.task.id,
          old_milestone_id: changes.task.milestone_id,
          new_milestone_id: inputs.milestone_id
        }
      end)
      |> Steps.commit()
      |> Steps.broadcast_project_update()
      |> Steps.respond(fn changes ->
        %{ task: OperatelyWeb.Api.Serializer.serialize(changes.updated_task, level: :full) }
      end)
    end
  end

  defmodule Create do
    @moduledoc """
    Creates a task in a project or space. Space requests use the persisted default board unless board_id selects another board in that space.
    """

    use TurboConnect.Mutation
    use OperatelyWeb.Api.EndpointHelpers

    inputs do
      field :type, :task_type, null: false
      field :id, :id, null: false
      field? :board_id, :id, null: true
      field? :milestone_id, :id, null: true
      field :name, :string, null: false
      field? :assignee_id, :id, null: true
      field? :assignee_ids, list_of(:id), null: true
      field? :description, :json, null: true
      field :due_date, :contextual_date, null: true
      field? :status, :task_status, null: false
    end

    outputs do
      field :task, :task, null: false
      field? :updated_milestone, :milestone, null: false
      field? :updated_space, :space, null: false
    end

    def call(_conn, %{type: :project, board_id: board_id}) when not is_nil(board_id), do: {:error, :bad_request}

    def call(conn, inputs = %{type: :project}) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_project(inputs.id)
      |> Steps.check_permissions(:can_edit)
      |> Steps.find_project_board()
      |> Steps.validate_milestone_belongs_to_project(inputs[:milestone_id])
      |> Steps.validate_assignees(Steps.assignee_ids(inputs))
      |> Steps.create_task(inputs)
      |> Steps.sync_created_task()
      |> Steps.save_activity(:task_adding, fn changes ->
        %{
          company_id: changes.project.company_id,
          space_id: changes.project.group_id,
          project_id: changes.project.id,
          milestone_id: changes.task.milestone_id,
          task_id: changes.task.id,
          board_id: changes.task.board_id,
          name: changes.task.name,
          description: changes.task.description
        }
      end)
      |> Steps.commit()
      |> Steps.broadcast_project_update()
      |> Steps.broadcast_review_count_update()
      |> Steps.respond(fn changes ->
        %{
          task: OperatelyWeb.Api.Serializer.serialize(changes.task, level: :full),
          updated_milestone: changes[:updated_milestone] && OperatelyWeb.Api.Serializer.serialize(changes.updated_milestone),
        }
      end)
    end

    def call(conn, inputs = %{type: :space}) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_space(inputs.id)
      |> Steps.check_permissions(:can_edit)
      |> Steps.find_board(inputs[:board_id])
      |> Steps.validate_assignees(Steps.assignee_ids(inputs))
      |> Steps.create_task(inputs)
      |> Steps.sync_created_task()
      |> Steps.save_activity(:task_adding, fn changes ->
        %{
          company_id: changes.space.company_id,
          space_id: changes.space.id,
          project_id: nil,
          milestone_id: nil,
          task_id: changes.task.id,
          board_id: changes.task.board_id,
          name: changes.task.name,
          description: changes.task.description
        }
      end)
      |> Steps.commit()
      |> Steps.broadcast_project_update()
      |> Steps.broadcast_review_count_update()
      |> Steps.respond(fn changes ->
        %{
          task: OperatelyWeb.Api.Serializer.serialize(changes.task, level: :full),
          updated_space: changes[:updated_space] && OperatelyWeb.Api.Serializer.serialize(changes.updated_space)
        }
      end)
    end
  end

  defmodule Delete do
    @moduledoc """
    Deletes a task.
    """

    use TurboConnect.Mutation
    use OperatelyWeb.Api.EndpointHelpers

    inputs do
      field :task_id, :id, null: false
      field :type, :task_type, null: false
    end

    outputs do
      field :success, :boolean
      field :updated_milestone, :milestone, null: true
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_task(inputs.task_id, inputs.type, [:assigned_people])
      |> Steps.check_task_permissions(:can_edit)
      |> Steps.lock_task()
      |> Steps.delete_task()
      |> Steps.save_activity(:task_deleting, &build_activity_content/1)
      |> Steps.commit()
      |> Steps.broadcast_project_update()
      |> Steps.broadcast_review_count_update()
      |> Steps.respond(fn changes ->
        %{
          success: true,
          updated_milestone: OperatelyWeb.Api.Serializer.serialize(changes[:updated_milestone])
        }
      end)
    end

    defp build_activity_content(changes) do
      base = %{
        milestone_id: changes.task.milestone_id,
        task_id: changes.task.id,
        name: changes.task.name
      }

      cond do
        Map.has_key?(changes, :project) and changes.project ->
          Map.merge(%{
            company_id: changes.project.company_id,
            space_id: changes.project.group_id,
            project_id: changes.project.id
          }, base)

        Map.has_key?(changes, :space) and changes.space ->
          Map.merge(%{
            company_id: changes.space.company_id,
            space_id: changes.space.id,
            project_id: nil
          }, base)
      end
    end
  end

  defmodule SharedMultiSteps do
    use Gettext, backend: OperatelyWeb.Gettext
    require Logger
    use OperatelyWeb.Api.EndpointHelpers
    alias Operately.Operations.Notifications
    alias Operately.Notifications.Subscription
    alias Operately.Operations.Notifications.Subscription, as: SubscriptionOps

    def start_transaction(conn) do
      Ecto.Multi.new()
      |> Ecto.Multi.put(:conn, conn)
      |> Ecto.Multi.put(:company_read_only, OperatelyWeb.Api.Helpers.company_read_only(conn))
      |> Ecto.Multi.run(:me, fn _repo, %{conn: conn} ->
        {:ok, conn.assigns.current_person}
      end)
    end

    def find_project(multi, project_id) do
      Ecto.Multi.run(multi, :project, fn _repo, %{me: me} ->
        case Operately.Projects.Project.get(me, id: project_id, opts: [preload: [:access_context]]) do
          {:ok, project} -> {:ok, project}
          {:error, _} -> {:error, {:not_found, gettext("Project not found")}}
        end
      end)
    end

    def find_space(multi, space_id) do
      Ecto.Multi.run(multi, :space, fn _repo, %{me: me} ->
        case Operately.Groups.Group.get(me, id: space_id, opts: [preload: [:access_context]]) do
          {:ok, space} -> {:ok, space}
          {:error, _} -> {:error, {:not_found, gettext("Space not found")}}
        end
      end)
    end

    def find_task(multi, task_id, type, preloads \\ []) when type in [:space, :project] do
      multi
      |> Ecto.Multi.run(:task, fn _repo, %{me: me} ->
        preloads = [type] ++ preloads

        case Operately.Tasks.Task.get(me, id: task_id, opts: [preload: preloads]) do
          {:ok, task} -> {:ok, task}
          {:error, _} -> {:error, {:not_found, gettext("Task not found")}}
        end
      end)
      |> Ecto.Multi.run(type, fn _repo, %{task: task} ->
        {:ok, Map.get(task, type)}
      end)
    end

    def find_project_by_task(multi, task_id) do
      Ecto.Multi.run(multi, :task, fn _repo, %{me: me} ->
        case Operately.Tasks.Task.get(me, id: task_id, opts: [preload: [:project]]) do
          {:ok, task} -> {:ok, task}
          {:error, _} -> {:error, {:not_found, gettext("Task not found")}}
        end
      end)
      |> Ecto.Multi.run(:project, fn _repo, %{task: task} ->
        case task.project do
          %Operately.Projects.Project{} = project -> {:ok, project}
          _ -> {:error, {:not_found, gettext("Project not found")}}
        end
      end)
    end

    def find_project_by_milestone(multi, milestone_id) do
      Ecto.Multi.run(multi, :milestone, fn _repo, %{me: me} ->
        case Operately.Projects.Milestone.get(me, id: milestone_id, opts: [preload: [:project]]) do
          {:ok, milestone} -> {:ok, milestone}
          {:error, _} -> {:error, {:not_found, gettext("Milestone not found")}}
        end
      end)
      |> Ecto.Multi.run(:project, fn _repo, %{milestone: milestone} ->
        case milestone.project do
          %Operately.Projects.Project{} = project -> {:ok, project}
          _ -> {:error, {:not_found, gettext("Project not found")}}
        end
      end)
    end

    def check_permissions(multi, permission) do
      Ecto.Multi.run(multi, :permissions, fn _repo, changes ->
        cond do
          Map.has_key?(changes, :project) and Ecto.assoc_loaded?(changes.project) ->
            Operately.Projects.Permissions.check(changes.project.request_info.access_level, permission, company_read_only: changes.company_read_only)

          Map.has_key?(changes, :space) and Ecto.assoc_loaded?(changes.space) ->
            Operately.Groups.Permissions.check(changes.space.request_info.access_level, permission, company_read_only: changes.company_read_only)

          true ->
            {:error, :forbidden}
        end
      end)
    end

    def check_task_permissions(multi, permission) do
      Ecto.Multi.run(multi, :permissions, fn _repo, %{task: task, company_read_only: company_read_only} ->
        Operately.Projects.Permissions.check(task.request_info.access_level, permission, company_read_only: company_read_only)
      end)
    end

    def lock_task(multi) do
      multi
      |> Ecto.Multi.run(:boards, fn _repo, %{task: task} -> Operately.Tasks.BoardSync.lock_boards([task.board_id]) end)
      |> Ecto.Multi.run(:locked_task, fn _repo, %{task: task, boards: boards} -> Operately.Tasks.BoardSync.lock_task(task, boards) end)
    end

    def check_milestone_permissions(multi, permission) do
      Ecto.Multi.run(multi, :permissions, fn _repo, %{milestone: milestone, company_read_only: company_read_only} ->
        Operately.Projects.Permissions.check(milestone.request_info.access_level, permission, company_read_only: company_read_only)
      end)
    end

    def update_task_status(multi, new_status) do
      multi
      |> Ecto.Multi.run(:updated_task, fn _repo, %{locked_task: task, boards: boards} ->
        with {:ok, status} <- validate_task_status(boards[task.board_id], new_status),
             {:ok, updated} <- task |> Operately.Tasks.Task.changeset(Operately.Tasks.Task.status_change_attrs(task, status)) |> Repo.update(),
             {:ok, _} <- Operately.Tasks.BoardSync.add_task(boards[task.board_id], updated) do
          {:ok, Repo.preload(updated, [:assigned_people, :space, :project])}
        end
      end)
      |> Operately.Search.IndexUpdates.enqueue(:search_task, "task", fn changes -> changes.updated_task.id end)
    end

    defp validate_task_status(board, status) do
      case Enum.find(board.task_statuses || [], &(status && &1.id == status.id)) do
        nil -> {:error, {:bad_request, gettext("Invalid status")}}
        current -> {:ok, current}
      end
    end

    def find_project_board(multi) do
      Ecto.Multi.run(multi, :board, fn _, %{project: project} ->
        with {:ok, board} <- Operately.Tasks.TaskBoard.for_project(project) do
          Operately.Tasks.BoardSync.lock_board(board.id)
        end
      end)
    end

    def find_board(multi, board_id) do
      Ecto.Multi.run(multi, :board, fn _repo, %{me: me, space: space} ->
        with {:ok, board} <- OperatelyWeb.Api.Tasks.BoardScope.resolve(me, space, board_id) do
          Operately.Tasks.BoardSync.lock_board(board.id)
        end
      end)
    end

    def update_task_due_date(multi, new_due_date) do
      Ecto.Multi.update(multi, :updated_task, fn %{locked_task: task} ->
        Operately.Tasks.Task.changeset(task, update_due_date_attrs(task, new_due_date))
      end)
    end

    def update_task_reminders(multi, reminders) do
      Ecto.Multi.run(multi, :updated_task, fn _repo, %{locked_task: task} ->
        changeset = Operately.Tasks.Task.changeset(task, %{reminders: reminders})

        cond do
          due_relative_reminders_without_due_date?(task, reminders) ->
            {:error, {:bad_request, gettext("Invalid reminders")}}

          changeset.valid? ->
            Operately.Repo.update(changeset)

          true ->
            {:error, {:bad_request, gettext("Invalid reminders")}}
        end
      end)
    end

    defp update_due_date_attrs(task, nil) do
      %{
        due_date: nil,
        reminders:
          (task.reminders || [])
          |> Enum.reject(&Operately.Tasks.Reminder.due_relative?/1)
          |> Enum.map(&reminder_attrs/1)
      }
    end

    defp update_due_date_attrs(_task, new_due_date), do: %{due_date: new_due_date}

    defp reminder_attrs(reminder) do
      reminder
      |> Map.from_struct()
      |> Map.take([:type, :days, :date])
    end

    defp due_relative_reminders_without_due_date?(task, reminders) do
      is_nil(task.due_date) and Enum.any?(reminders, &Operately.Tasks.Reminder.due_relative?/1)
    end

    def update_task_name(multi, new_name) do
      multi
      |> Ecto.Multi.run(:updated_task, fn repo, %{locked_task: task} ->
        changeset = Operately.Tasks.Task.changeset(task, %{name: new_name})

        case repo.update(changeset) do
          {:error, %Ecto.Changeset{errors: [name: {"can't be blank", _}]}} ->
            {:error, {:bad_request, gettext("Name is required"), %{field: "name"}}}

          result ->
            result
        end
      end)
      |> Operately.Search.IndexUpdates.enqueue(:search_task, "task", fn changes -> changes.updated_task.id end)
    end

    def update_task_description(multi, description) do
      multi
      |> Ecto.Multi.run(:locked_task, fn repo, %{task: task} ->
        # Compare mentions against the last saved edit, even when two edits overlap.
        case Repo.Locking.lock_for_update(repo, task) do
          {:ok, current} when current.project_id == task.project_id and current.space_id == task.space_id -> {:ok, current}
          _ -> {:error, :not_found}
        end
      end)
      |> Ecto.Multi.update(:updated_task, fn %{me: me, locked_task: task} ->
        Operately.Tasks.Task.changeset(task, %{description: description})
        |> Operately.Blobs.Attachments.track(me)
      end)
      |> Ecto.Multi.merge(fn changes ->
        Ecto.Multi.new()
        |> Ecto.Multi.run(:subscription_list, fn _repo, _changes ->
          Operately.Notifications.SubscriptionList.get(:system, id: changes.locked_task.subscription_list_id)
        end)
        |> SubscriptionOps.insert(changes.me, %{content: description, subscriber_ids: []})
      end)
      |> Operately.Search.IndexUpdates.enqueue(:search_task, "task", fn changes -> changes.updated_task.id end)
    end

    def assignee_ids(inputs) do
      ids =
        case Map.fetch(inputs, :assignee_ids) do
          {:ok, nil} -> []
          {:ok, ids} when is_list(ids) -> ids
          :error -> Elixir.List.wrap(inputs[:assignee_id])
        end

      ids
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()
    end

    def validate_assignees(multi, person_ids) do
      Ecto.Multi.run(multi, :company_members, fn _repo, changes ->
        case changes[:project] || changes[:space] do
          %{company_id: company_id} when company_id == changes.me.company_id ->
            case Operately.People.validate_active_company_members(company_id, person_ids) do
              :ok -> {:ok, :valid}
              {:error, :invalid_company_member} -> {:error, :bad_request}
            end

          _ ->
            {:error, :not_found}
        end
      end)
    end

    def update_task_assignee(multi, new_assignee_id) do
      update_task_assignees(multi, Elixir.List.wrap(new_assignee_id) |> Enum.reject(&is_nil/1))
    end

    def update_task_assignees(multi, new_assignee_ids) do
      new_assignee_ids = new_assignee_ids |> Enum.reject(&is_nil/1) |> Enum.uniq()

      multi
      |> Ecto.Multi.run(:clear_existing_assignees, fn _repo, %{locked_task: task} ->
        current_assignees = Operately.Tasks.list_task_assignees(task)
        new_assignee_set = MapSet.new(new_assignee_ids)

        Enum.each(current_assignees, fn assignee ->
          if MapSet.member?(new_assignee_set, assignee.person_id) do
            :ok
          else
            Operately.Repo.delete!(assignee)
          end
        end)

        {:ok, :cleared}
      end)
      |> Ecto.Multi.run(:updated_task, fn _repo, %{locked_task: task} ->
        current_assignee_ids =
          Operately.Tasks.list_task_assignees(task)
          |> MapSet.new(& &1.person_id)

        new_assignee_ids
        |> Enum.reject(&MapSet.member?(current_assignee_ids, &1))
        |> Enum.each(fn assignee_id ->
          {:ok, _} =
            Operately.Tasks.Assignee.changeset(%{
              task_id: task.id,
              person_id: assignee_id
            })
            |> Operately.Repo.insert()
        end)

        updated_task = Operately.Repo.preload(task, :assigned_people, force: true)

        {:ok, updated_task}
      end)
      |> Ecto.Multi.run(:assignee_subscription, fn _repo, %{locked_task: task} ->
        ensure_subscriptions(task.subscription_list_id, new_assignee_ids, :invited)
      end)
      |> maybe_add_assignee_contributors(new_assignee_ids)
    end

    def delete_task(multi) do
      multi
      |> Operately.Search.IndexUpdates.delete(:search_task, "task", fn changes -> changes.task.id end)
      |> Ecto.Multi.run(:delete_task, fn repo, %{locked_task: task, boards: boards} ->
        with {:ok, _} <- Operately.Tasks.BoardSync.remove_task(boards[task.board_id], task) do
          repo.delete(task)
        end
      end)
    end

    def validate_milestone_belongs_to_project(multi, milestone_id) do
      Ecto.Multi.run(multi, :validate_milestone, fn _repo, %{project: project} ->
        case milestone_id do
          nil ->
            {:ok, nil}

          _ ->
            milestone = Operately.Projects.get_milestone!(milestone_id)

            if milestone.project_id == project.id do
              {:ok, milestone}
            else
              {:error, gettext("Milestone must belong to the same project as the task")}
            end
        end
      end)
    end

    def validate_milestone_if_changed(multi, new_milestone_id) do
      Ecto.Multi.run(multi, :validate_milestone, fn _repo, %{task: task, project: project} ->
        # Only validate if milestone is changing
        if task.milestone_id != new_milestone_id do
          case new_milestone_id do
            nil ->
              {:ok, nil}

            _ ->
              milestone = Operately.Projects.get_milestone!(new_milestone_id)

              if milestone.project_id == project.id do
                {:ok, milestone}
              else
                {:error, gettext("Milestone must belong to the same project as the task")}
              end
          end
        else
          # No change, no validation needed
          {:ok, nil}
        end
      end)
    end

    def update_task_milestone_if_changed(multi, new_milestone_id) do
      Ecto.Multi.run(multi, :updated_task, fn _repo, %{task: task, validate_milestone: milestone} ->
        # Check if milestone_id is different from current task.milestone_id
        if task.milestone_id != new_milestone_id do
          {:ok, updated_task} = Operately.Tasks.update_task(task, %{milestone_id: new_milestone_id})
          {:ok, Map.put(updated_task, :milestone, milestone)}
        else
          # No change needed, return the existing task
          {:ok, task}
        end
      end)
    end

    def update_milestone_and_ordering(multi, new_milestone_id, index) do
      Ecto.Multi.merge(multi, fn %{me: me, project: project, task: task} ->
        Operately.Operations.MilestoneOrderingStateUpdating.run(me, project, task, new_milestone_id, index)
      end)
    end

    def sync_created_task(multi) do
      Ecto.Multi.run(multi, :updated_space, fn _repo, changes ->
        with {:ok, board} <- Operately.Tasks.BoardSync.add_task(changes[:board], changes.task) do
          if board && changes[:space] do
            space = if board.id == changes.space.default_task_board_id, do: %{changes.space | default_task_board: board}, else: Repo.preload(changes.space, :default_task_board)
            {:ok, space}
          else
            {:ok, nil}
          end
        end
      end)
    end

    def create_task(multi, inputs) do
      assignee_ids = assignee_ids(inputs)

      multi
      |> Notifications.SubscriptionList.insert(%{send_to_everyone: false, subscription_parent_type: subscription_parent_type(inputs.type)})
      |> Ecto.Multi.run(:creator_subscription, fn _repo, %{me: me, subscription_list: subscription_list} ->
        ensure_subscription(subscription_list.id, me.id, :joined)
      end)
      |> Ecto.Multi.run(:new_task, fn _repo, changes ->
        context = get_context_from_changes(changes)
        {project_id, space_id} = get_ids_from_context(changes)
        milestone_id = if space_id, do: nil, else: inputs[:milestone_id]

        with {:ok, status} <- validate_or_get_default_status(context, inputs[:status]) do
          Operately.Tasks.Task.changeset(%{
            name: inputs.name,
            description: inputs[:description] || %{},
            milestone_id: milestone_id,
            project_id: project_id,
            space_id: space_id,
            board_id: changes[:board] && changes.board.id,
            creator_id: changes.me.id,
            due_date: inputs.due_date,
            subscription_list_id: changes.subscription_list.id,
            task_status: status,
            status: status.value,
            closed_at: closed_at_for_status(status)
          })
          |> Operately.Blobs.Attachments.track(changes.me)
          |> Repo.insert()
        end
      end)
      |> Notifications.SubscriptionList.update(:new_task)
      |> Ecto.Multi.run(:assignees, fn _repo, %{new_task: new_task} ->
        assignees =
          Enum.map(assignee_ids, fn assignee_id ->
            Operately.Tasks.Assignee.changeset(%{task_id: new_task.id, person_id: assignee_id})
            |> Repo.insert!()
          end)

        {:ok, assignees}
      end)
      |> Ecto.Multi.run(:assignee_subscription, fn _repo, %{subscription_list: subscription_list} ->
        ensure_subscriptions(subscription_list.id, assignee_ids, :invited)
      end)
      |> Ecto.Multi.run(:mentioned_subscriptions, fn _repo, %{subscription_list: subscription_list} ->
        mentioned_ids = Operately.Activities.Notifications.MentionedPeople.ids(inputs[:description])
        ensure_subscriptions(subscription_list.id, mentioned_ids, :mentioned)
      end)
      |> maybe_add_assignee_contributors(assignee_ids)
      |> Ecto.Multi.run(:task, fn _repo, changes ->
        task = Repo.preload(changes.new_task, :assigned_people)
        task = maybe_attach_milestone(task, changes)
        {:ok, task}
      end)
      |> Operately.Search.IndexUpdates.enqueue(:search_task, "task", fn changes -> changes.new_task.id end)
    end

    defp closed_at_for_status(status) do
      if status.closed do
        now_truncated()
      else
        nil
      end
    end

    defp now_truncated do
      NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
    end

    defp subscription_parent_type(:space), do: :space_task
    defp subscription_parent_type(:project), do: :project_task

    defp maybe_attach_milestone(task, changes) do
      case Map.get(changes, :validate_milestone) do
        nil -> task
        milestone -> Map.put(task, :milestone, milestone)
      end
    end

    defp maybe_add_assignee_contributors(multi, assignee_ids) when assignee_ids == [] or is_nil(assignee_ids), do: multi

    defp maybe_add_assignee_contributors(multi, assignee_ids) do
      Ecto.Multi.run(multi, :assignee_contributor, fn repo, changes ->
        cond do
          Map.has_key?(changes, :project) and changes.project ->
            assignee_ids
            |> Enum.map(&ensure_project_contributor(repo, changes.project, &1))
            |> collect_results()

          Map.has_key?(changes, :space) and changes.space ->
            {:ok, :skipped}

          true ->
            {:ok, :skipped}
        end
      end)
    end

    defp collect_results(results) do
      case Enum.find(results, fn result -> match?({:error, _}, result) end) do
        nil -> {:ok, Enum.map(results, fn {:ok, value} -> value end)}
        {:error, error} -> {:error, error}
      end
    end

    defp ensure_project_contributor(repo, project, assignee_id) do
      Operately.Projects.ProjectParticipation.ensure_assignee_contributor(repo, project, assignee_id)
    end

    defp ensure_subscriptions(subscription_list_id, person_ids, type) do
      person_ids
      |> Enum.map(&ensure_subscription(subscription_list_id, &1, type))
      |> collect_results()
    end

    defp ensure_subscription(nil, _person_id, _type), do: {:ok, nil}
    defp ensure_subscription(_subscription_list_id, nil, _type), do: {:ok, nil}

    defp ensure_subscription(subscription_list_id, person_id, type) do
      case Subscription.get(:system, subscription_list_id: subscription_list_id, person_id: person_id) do
        {:error, :not_found} ->
          Operately.Notifications.create_subscription(%{
            subscription_list_id: subscription_list_id,
            person_id: person_id,
            type: type
          })

        {:ok, subscription} ->
          Operately.Notifications.update_subscription(subscription, %{canceled: false})
      end
    end

    def save_activity(multi, activity_type, callback) do
      Ecto.Multi.merge(multi, fn changes ->
        Operately.Activities.insert_sync(Ecto.Multi.new(), changes.me.id, activity_type, fn _ -> callback.(changes) end)
      end)
    end

    defp get_context_from_changes(changes) do
      cond do
        Map.has_key?(changes, :board) -> changes.board
        Map.has_key?(changes, :project) -> changes.project
        true -> nil
      end
    end

    defp get_ids_from_context(changes) do
      cond do
        Map.has_key?(changes, :project) -> {changes.project.id, nil}
        Map.has_key?(changes, :space) -> {nil, changes.space.id}
        true -> {nil, nil}
      end
    end

    defp validate_or_get_default_status(context, nil) when not is_nil(context) do
      default_status =
        case context do
          %Operately.Projects.Project{} -> Operately.Projects.Project.get_default_task_status(context)
          %Operately.Tasks.TaskBoard{} -> Operately.Tasks.TaskBoard.get_default_task_status(context)
        end

      if default_status, do: {:ok, Map.from_struct(default_status)}, else: {:error, {:bad_request, gettext("Invalid status")}}
    end

    defp validate_or_get_default_status(context, status) when not is_nil(context) do
      with {:ok, current} <- validate_task_status(context, status) do
        {:ok, Map.from_struct(current)}
      end
    end

    def commit(multi) do
      Operately.Repo.transaction(multi)
    end

    def respond(result, ok_callback, error_callback \\ &handle_error/1) do
      case result do
        {:ok, changes} ->
          {:ok, ok_callback.(changes)}

        {:error, _, :idempotent, changes} ->
          {:ok, ok_callback.(changes)}

        e ->
          error_callback.(e)
      end
    end

    def broadcast_project_update(result) do
      OperatelyWeb.Api.Subscriptions.ProjectUpdated.broadcast_result(result, fn changes ->
        case changes[:project] do
          %Operately.Projects.Project{id: id} -> id
          _ -> nil
        end
      end)
    end

    def broadcast_review_count_update(result) do
      case result do
        {:ok, changes} ->
          broadcast(changes[:task])
          broadcast(changes[:updated_task])

        _result ->
          :ok
      end

      result
    end

    defp broadcast(task = %Operately.Tasks.Task{}) do
      Enum.each(task.assigned_people, fn person ->
        OperatelyWeb.Api.Subscriptions.AssignmentsCount.broadcast(person_id: person.id)
      end)
    end

    defp broadcast(_), do: :ok

    defp handle_error(reason) do
      case reason do
        {:error, _step, {:bad_request, message, details}, _changes} ->
          {:error, :bad_request, message, details}

        {:error, _failed_operation, {:not_found, message}, _changes} ->
          {:error, :not_found, message}

        {:error, step, %Ecto.Changeset{}, _changes} when step in [:updated_task, :new_task] ->
          {:error, :bad_request}

        {:error, _failed_operation, :not_found, _changes} ->
          {:error, :not_found}

        {:error, _failed_operation, :forbidden, _changes} ->
          {:error, :forbidden}

        {:error, _failed_operation, :bad_request, _changes} ->
          {:error, :bad_request}

        {:error, _failed_operation, {:bad_request, message}, _changes} ->
          {:error, :bad_request, message}

        {:error, _failed_operation, {:validation, message}, _changes} ->
          {:error, :bad_request, message}

        {:error, :validate_milestone, message, _changes} ->
          {:error, :bad_request, message}

        {:error, _failed_operation, reason, _changes} ->
          Logger.error("Transaction failed: #{inspect(reason)}")
          {:error, :internal_server_error}

        e ->
          Logger.error("Unexpected error: #{inspect(e)}")
          {:error, :internal_server_error}
      end
    end
  end
end
