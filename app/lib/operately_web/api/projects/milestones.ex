defmodule OperatelyWeb.Api.Projects.Milestones do
  alias __MODULE__.SharedMultiSteps, as: Steps
  alias OperatelyWeb.Api.Serializer

  defmodule ListTasks do
    @moduledoc """
    Lists all tasks associated with a project milestone.
    """

    use TurboConnect.Query

    inputs do
      field :milestone_id, :id, null: false
    end

    outputs do
      field :tasks, list_of(:task), null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_milestone(inputs.milestone_id)
      |> Steps.check_permissions(:can_view)
      |> Steps.get_milestone_tasks()
      |> Steps.commit()
      |> Steps.respond(fn changes ->
        %{tasks: Serializer.serialize(changes.tasks, level: :full)}
      end)
    end
  end

  defmodule UpdateKanban do
    @moduledoc """
    Updates the kanban state for a task within a milestone and changes the task status.
    """

    use TurboConnect.Mutation

    inputs do
      field :milestone_id, :id, null: false
      field :task_id, :id, null: false
      field :status, :task_status, null: false
      field :kanban_state, :json, null: false
    end

    outputs do
      field :task, :task
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_milestone(inputs.milestone_id)
      |> Steps.find_task(inputs.task_id)
      |> Steps.check_task_permissions(:can_edit)
      |> Steps.update_milestone_kanban_state(inputs.status, inputs.kanban_state)
      |> Steps.commit()
      |> Steps.broadcast_project_update()
      |> Steps.broadcast_review_count_update()
      |> Steps.respond(fn changes ->
        %{task: Serializer.serialize(changes.updated_task_with_preloads, level: :full)}
      end)
    end
  end

  defmodule UpdateTitle do
    @moduledoc """
    Updates the title of a project milestone.
    """

    use TurboConnect.Mutation

    inputs do
      field :milestone_id, :id, null: false
      field :title, :string, null: false
    end

    outputs do
      field :milestone, :milestone
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_milestone(inputs.milestone_id)
      |> Steps.check_permissions(:can_edit)
      |> Steps.update_milestone_title(inputs.title)
      |> Steps.enqueue_milestone(:updated_milestone)
      |> Steps.save_activity(:milestone_title_updating, fn changes ->
        %{
          company_id: changes.project.company_id,
          space_id: changes.project.group_id,
          project_id: changes.project.id,
          milestone_id: changes.milestone.id,
          old_title: changes.milestone.title,
          new_title: changes.updated_milestone.title
        }
      end)
      |> Steps.commit()
      |> Steps.broadcast_project_update()
      |> Steps.respond(fn changes ->
        %{milestone: Serializer.serialize(changes.updated_milestone)}
      end)
    end
  end

  defmodule UpdateDescription do
    @moduledoc """
    Updates the description of a project milestone.
    """

    use TurboConnect.Mutation

    inputs do
      field :milestone_id, :id, null: false
      field :description, :json, null: false
    end

    outputs do
      field :milestone, :milestone
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_milestone(inputs.milestone_id)
      |> Steps.check_permissions(:can_edit)
      |> Steps.update_milestone_description(inputs.description)
      |> Steps.enqueue_milestone(:updated_milestone)
      |> Steps.save_activity(:milestone_description_updating, fn changes ->
        %{
          company_id: changes.project.company_id,
          space_id: changes.project.group_id,
          project_id: changes.project.id,
          milestone_id: changes.milestone.id,
          milestone_name: changes.milestone.title,
          has_description: Operately.RichContent.empty?(inputs.description),
          description: inputs.description
        }
      end)
      |> Steps.commit()
      |> Steps.broadcast_project_update()
      |> Steps.respond(fn changes ->
        %{milestone: Serializer.serialize(changes.updated_milestone)}
      end)
    end
  end

  defmodule UpdateDueDate do
    @moduledoc """
    Updates the due date of a project milestone.
    """

    use TurboConnect.Mutation

    inputs do
      field :milestone_id, :id, null: false
      field :due_date, :contextual_date, null: true
    end

    outputs do
      field :milestone, :milestone
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_milestone(inputs.milestone_id)
      |> Steps.check_permissions(:can_edit)
      |> Steps.update_milestone_due_date(inputs.due_date)
      |> Steps.enqueue_milestone(:updated_milestone)
      |> Steps.save_activity(:milestone_due_date_updating, fn changes ->
        %{
          company_id: changes.project.company_id,
          space_id: changes.project.group_id,
          project_id: changes.project.id,
          milestone_id: changes.milestone.id,
          milestone_name: changes.milestone.title,
          old_due_date: changes.milestone.timeframe && changes.milestone.timeframe.contextual_end_date,
          new_due_date: inputs.due_date
        }
      end)
      |> Steps.commit()
      |> Steps.broadcast_project_update()
      |> Steps.broadcast_review_count_update()
      |> Steps.respond(fn changes ->
        %{milestone: Serializer.serialize(changes.updated_milestone)}
      end)
    end
  end

  defmodule Delete do
    @moduledoc """
    Deletes a project milestone.
    """

    use TurboConnect.Mutation

    inputs do
      field :milestone_id, :id, null: false
    end

    outputs do
      field :success, :boolean
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_milestone(inputs.milestone_id)
      |> Steps.check_permissions(:can_edit)
      |> Steps.save_activity(:milestone_deleting, fn changes ->
        %{
          company_id: changes.project.company_id,
          space_id: changes.project.group_id,
          project_id: changes.project.id,
          milestone_id: changes.milestone.id,
          milestone_name: changes.milestone.title
        }
      end)
      |> Steps.delete_milestone()
      |> Steps.remove_milestone_from_ordering_state()
      |> Steps.commit()
      |> Steps.broadcast_project_update()
      |> Steps.broadcast_review_count_update()
      |> Steps.respond(fn _ -> %{success: true} end)
    end
  end

  defmodule UpdateOrdering do
    @moduledoc """
    Updates the ordering state of milestones within a project.
    """

    use TurboConnect.Mutation

    inputs do
      field :project_id, :id, null: false
      field :ordering_state, list_of(:string), null: false
    end

    outputs do
      field :project, :project
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_project(inputs.project_id)
      |> Steps.check_project_permissions(:can_edit)
      |> Steps.validate_ordering_state(inputs.ordering_state)
      |> Steps.update_project_ordering_state()
      |> Steps.commit()
      |> Steps.broadcast_project_update()
      |> Steps.respond(fn changes ->
        %{project: Serializer.serialize(changes.updated_project, level: :full)}
      end)
    end
  end

  defmodule SharedMultiSteps do
    use Gettext, backend: OperatelyWeb.Gettext
    import Ecto.Query, only: [from: 2]
    require Logger
    alias Operately.Projects.OrderingState
    alias Operately.Tasks.Task
    alias OperatelyWeb.Paths
    alias Operately.Operations.Notifications.Subscription, as: SubscriptionOps

    def start_transaction(conn) do
      Ecto.Multi.new()
      |> Ecto.Multi.put(:conn, conn)
      |> Ecto.Multi.run(:me, fn _repo, %{conn: conn} ->
        {:ok, conn.assigns.current_person}
      end)
    end

    def find_project(multi, project_id) do
      Ecto.Multi.run(multi, :project, fn _repo, %{me: me} ->
        case Operately.Projects.Project.get(me, id: project_id, opts: [preload: [:access_context, :milestones, :task_board]]) do
          {:ok, project} -> {:ok, project}
          {:error, _} -> {:error, {:not_found, gettext("Project not found")}}
        end
      end)
    end

    def find_milestone(multi, milestone_id) do
      Ecto.Multi.run(multi, :milestone, fn _repo, %{me: me} ->
        case Operately.Projects.Milestone.get(me, id: milestone_id, opts: [preload: [project: :champion]]) do
          {:ok, milestone} -> {:ok, milestone}
          {:error, _} -> {:error, {:not_found, gettext("Milestone not found")}}
        end
      end)
      |> Ecto.Multi.run(:project, fn _repo, %{milestone: milestone} ->
        {:ok, milestone.project}
      end)
    end

    def find_task(multi, task_id) do
      Ecto.Multi.run(multi, :task, fn _repo, %{me: me} ->
        case Operately.Tasks.Task.get(me, id: task_id, opts: [preload: [:assigned_people]]) do
          {:ok, task} -> {:ok, task}
          {:error, _} -> {:error, {:not_found, gettext("Task not found")}}
        end
      end)
    end

    def check_task_permissions(multi, permission) do
      Ecto.Multi.run(multi, :permissions, fn _repo, %{task: task, conn: conn} ->
        Operately.Projects.Permissions.check(task.request_info.access_level, permission, company_read_only: OperatelyWeb.Api.Helpers.company_read_only(conn))
      end)
    end

    def update_milestone_kanban_state(multi, status, kanban_state) do
      Ecto.Multi.merge(multi, fn %{me: me, milestone: milestone, project: project, task: task} ->
        scope = %{type: :milestone, milestone: milestone, project: project}
        Operately.Operations.KanbanStateUpdating.run(me, scope, task, status, kanban_state)
      end)
    end

    def check_permissions(multi, permission) do
      Ecto.Multi.run(multi, :permissions, fn _repo, %{milestone: milestone, conn: conn} ->
        Operately.Projects.Permissions.check(milestone.request_info.access_level, permission, company_read_only: OperatelyWeb.Api.Helpers.company_read_only(conn))
      end)
    end

    def check_project_permissions(multi, permission) do
      Ecto.Multi.run(multi, :permissions, fn _repo, %{project: project, conn: conn} ->
        Operately.Projects.Permissions.check(project.request_info.access_level, permission, company_read_only: OperatelyWeb.Api.Helpers.company_read_only(conn))
      end)
    end

    def validate_ordering_state(multi, ordering_state) do
      Ecto.Multi.run(multi, :validated_ordering_state, fn _repo, %{project: project} ->
        project_ids = milestone_short_ids(project)
        provided_ids = Enum.uniq(ordering_state || [])

        case Enum.reject(provided_ids, &(&1 in project_ids)) do
          [] ->
            existing_ids =
              project.milestones_ordering_state
              |> OrderingState.load()
              |> Enum.filter(&(&1 in project_ids))

            completed_state =
              provided_ids
              |> append_missing(existing_ids)
              |> append_missing(project_ids)

            {:ok, completed_state}

          _invalid ->
            {:error, {:bad_request, gettext("Some milestone IDs do not belong to this project")}}
        end
      end)
    end

    def update_project_ordering_state(multi) do
      Ecto.Multi.run(multi, :updated_project, fn _repo, %{
        project: project,
        validated_ordering_state: ordering_state
      } ->
        Operately.Projects.update_project(project, %{milestones_ordering_state: ordering_state})
      end)
    end

    def update_milestone_title(multi, new_title) do
      Ecto.Multi.run(multi, :validate_title, fn _repo, _changes ->
        if String.trim(new_title) == "" do
          {:error, gettext("Title cannot be empty")}
        else
          {:ok, new_title}
        end
      end)
      |> Ecto.Multi.update(:updated_milestone, fn %{milestone: milestone} ->
        Operately.Projects.Milestone.changeset(milestone, %{title: new_title})
      end)
    end

    def update_milestone_due_date(multi, new_due_date) do
      Ecto.Multi.update(multi, :updated_milestone, fn %{milestone: milestone} ->
        cond do
          new_due_date == nil && milestone.timeframe == nil ->
            Operately.Projects.Milestone.changeset(milestone, %{timeframe: nil})

          milestone.timeframe == nil ->
            Operately.Projects.Milestone.changeset(milestone, %{
              timeframe: %{
                contextual_start_date: nil,
                contextual_end_date: new_due_date
              }
            })

          true ->
            Operately.Projects.Milestone.changeset(milestone, %{
              timeframe: %{
                contextual_start_date: milestone.timeframe.contextual_start_date,
                contextual_end_date: new_due_date
              }
            })
        end
      end)
    end

    def update_milestone_description(multi, new_description) do
      multi
      |> Ecto.Multi.update(:updated_milestone, fn %{me: me, milestone: milestone} ->
        Operately.Projects.Milestone.changeset(milestone, %{description: new_description})
        |> Operately.Blobs.Attachments.track(me)
      end)
      |> Ecto.Multi.merge(fn changes ->
        Ecto.Multi.new()
        |> Ecto.Multi.run(:subscription_list, fn _repo, _changes ->
          Operately.Notifications.SubscriptionList.get(:system, id: changes.milestone.subscription_list_id)
        end)
        |> SubscriptionOps.insert(changes.me, %{content: new_description, subscriber_ids: []})
      end)
    end

    def delete_milestone(multi) do
      multi
      |> Ecto.Multi.run(:milestone_task_ids, fn repo, %{milestone: milestone} ->
        ids = from(task in Operately.Tasks.Task, where: task.milestone_id == ^milestone.id, select: task.id) |> repo.all()
        {:ok, ids}
      end)
      |> Operately.Search.IndexUpdates.delete(:search_milestone, "milestone", fn changes -> changes.milestone.id end)
      |> Operately.Search.IndexUpdates.delete(:search_milestone_tasks, "task", fn changes -> changes.milestone_task_ids end)
      |> Ecto.Multi.run(:delete_milestone, fn repo, %{milestone: milestone} ->
        case repo.delete(milestone) do
          {:ok, deleted_milestone} -> {:ok, deleted_milestone}
          {:error, changeset} -> {:error, changeset}
        end
      end)
    end

    def enqueue_milestone(multi, result_key) do
      Operately.Search.IndexUpdates.enqueue(multi, :search_milestone, "milestone", fn changes ->
        Map.fetch!(changes, result_key).id
      end)
    end

    def remove_milestone_from_ordering_state(multi) do
      Ecto.Multi.run(multi, :updated_project_ordering_state, fn _, changes ->
        project = Map.fetch!(changes, :project)
        milestone = Map.fetch!(changes, :delete_milestone)

        updated_state =
          project.milestones_ordering_state
          |> OrderingState.load()
          |> OrderingState.remove_milestone(milestone)

        Operately.Projects.update_project(project, %{milestones_ordering_state: updated_state})
      end)
    end

    def get_milestone_tasks(multi) do
      Ecto.Multi.run(multi, :tasks, fn _repo, %{milestone: milestone} ->
        tasks =
          from(task in Ecto.assoc(milestone, :tasks),
            order_by: ^Task.creation_order(),
            preload: [:assigned_people, :milestone, subscription_list: [subscriptions: :person]]
          )
          |> Operately.Repo.all()
          |> Task.load_comments_count()

        {:ok, tasks}
      end)
    end

    def save_activity(multi, activity_type, callback) do
      Ecto.Multi.merge(multi, fn changes ->
        Operately.Activities.insert_sync(Ecto.Multi.new(), changes.me.id, activity_type, fn _ ->
          callback.(changes)
        end)
      end)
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
          broadcast(changes[:updated_task_with_preloads] || changes[:updated_task])
          broadcast(changes[:milestone])
          broadcast(changes[:project])

        _result ->
          :ok
      end

      result
    end

    defp broadcast(milestone = %Operately.Projects.Milestone{}) do
      broadcast(milestone.project)
    end

    defp broadcast(project = %Operately.Projects.Project{}) do
      if Ecto.assoc_loaded?(project.champion) and not is_nil(project.champion) do
        broadcast(project.champion.id)
      end
    end

    defp broadcast(task = %Operately.Tasks.Task{}) do
      if Ecto.assoc_loaded?(task.assigned_people) do
        Enum.each(task.assigned_people, fn person ->
          broadcast(person.id)
        end)
      end
    end

    defp broadcast(person_id) when is_binary(person_id) do
      OperatelyWeb.Api.Subscriptions.AssignmentsCount.broadcast(person_id: person_id)
    end

    defp broadcast(_), do: :ok

    defp milestone_short_ids(project) do
      project
      |> Map.get(:milestones, [])
      |> Enum.map(&Paths.milestone_id/1)
    end

    defp append_missing(base, candidates) do
      Enum.reduce(candidates, base, fn id, acc ->
        if id in acc do
          acc
        else
          acc ++ [id]
        end
      end)
    end

    defp handle_error(reason) do
      case reason do
        {:error, _failed_operation, {:not_found, message}, _changes} ->
          {:error, :not_found, message}

        {:error, :updated_milestone, %Ecto.Changeset{}, _changes} ->
          {:error, :bad_request}

        {:error, _failed_operation, :not_found, _changes} ->
          {:error, :not_found}

        {:error, _failed_operation, :forbidden, _changes} ->
          {:error, :forbidden}

        {:error, _failed_operation, {:bad_request, message}, _changes} when is_binary(message) ->
          {:error, :bad_request, message}

        {:error, :validate_title, message, _changes} when is_binary(message) ->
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
