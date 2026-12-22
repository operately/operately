defmodule OperatelyWeb.Api.Goals do
  alias __MODULE__.SharedMultiSteps, as: Steps

  alias Operately.Goals.{Goal, Target}
  alias Operately.Access
  alias Operately.Access.Binding
  alias Operately.People
  alias OperatelyWeb.Api.Serializer

  defmodule SearchParentGoal do
    @moduledoc """
    Searches for potential parent goals for a given goal.
    """

    use TurboConnect.Query

    inputs do
      field :query, :string, null: false
      field :goal_id, :id, null: false
    end

    outputs do
      field :goals, list_of(:goal), null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_goal(inputs.goal_id)
      |> Steps.check_permissions(:can_view)
      |> Steps.find_potential_parent_goals(inputs.query)
      |> Steps.commit()
      |> Steps.respond(fn changes ->
        %{goals: Serializer.serialize(changes.goals, level: :essential)}
      end)
    end
  end

  defmodule UpdateName do
    @moduledoc """
    Updates the name of a goal.
    """

    use TurboConnect.Mutation

    inputs do
      field :goal_id, :id, null: false
      field :name, :string, null: false
    end

    outputs do
      field :success, :boolean, null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_goal(inputs.goal_id)
      |> Steps.check_permissions(:can_edit)
      |> Steps.update_goal_name(inputs.name)
      |> Steps.save_activity(:goal_name_updating, fn changes ->
        %{
          company_id: changes.goal.company_id,
          space_id: changes.goal.group_id,
          goal_id: changes.goal.id,
          old_name: changes.goal.name,
          new_name: changes.updated_goal.name
        }
      end)
      |> Steps.commit()
      |> Steps.respond(fn _ -> %{success: true} end)
    end
  end

  defmodule UpdateDescription do
    @moduledoc """
    Updates the description of a goal.
    """

    use TurboConnect.Mutation

    inputs do
      field :goal_id, :id, null: false
      field :description, :json, null: false
    end

    outputs do
      field :success, :boolean, null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_goal(inputs.goal_id)
      |> Steps.check_permissions(:can_edit)
      |> Steps.update_goal_description(inputs.description)
      |> Steps.save_activity(:goal_description_changed, fn changes ->
        %{
          company_id: changes.goal.company_id,
          space_id: changes.goal.group_id,
          goal_id: changes.goal.id,
          goal_name: changes.goal.name,
          old_description: changes.goal.description,
          new_description: inputs.description,
          has_description: Operately.RichContent.empty?(inputs.description)
        }
      end)
      |> Steps.commit()
      |> Steps.respond(fn _ -> %{success: true} end)
    end
  end

  defmodule UpdateDueDate do
    @moduledoc """
    Updates the due date of a goal.
    """

    use TurboConnect.Mutation

    inputs do
      field :goal_id, :id, null: false
      field :due_date, :contextual_date, null: true
    end

    outputs do
      field :success, :boolean, null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_goal(inputs.goal_id)
      |> Steps.check_permissions(:can_edit)
      |> Steps.update_goal_due_date(inputs.due_date)
      |> Steps.save_activity(:goal_due_date_updating, fn changes ->
        %{
          company_id: changes.goal.company_id,
          space_id: changes.goal.group_id,
          goal_id: changes.goal.id,
          old_due_date: Operately.ContextualDates.Timeframe.end_date(changes.goal.timeframe),
          new_due_date: Operately.ContextualDates.Timeframe.end_date(changes.updated_goal.timeframe)
        }
      end)
      |> Steps.commit()
      |> Steps.respond(fn _ -> %{success: true} end)
    end
  end

  defmodule UpdateStartDate do
    @moduledoc """
    Updates the start date of a goal.
    """

    use TurboConnect.Mutation

    inputs do
      field :goal_id, :id, null: false
      field :start_date, :contextual_date, null: true
    end

    outputs do
      field :success, :boolean, null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_goal(inputs.goal_id)
      |> Steps.check_permissions(:can_edit)
      |> Steps.update_goal_start_date(inputs.start_date)
      |> Steps.save_activity(:goal_start_date_updating, fn changes ->
        %{
          company_id: changes.goal.company_id,
          space_id: changes.goal.group_id,
          goal_id: changes.goal.id,
          old_start_date: Operately.ContextualDates.Timeframe.start_date(changes.goal.timeframe),
          new_start_date: Operately.ContextualDates.Timeframe.start_date(changes.updated_goal.timeframe)
        }
      end)
      |> Steps.commit()
      |> Steps.respond(fn _ -> %{success: true} end)
    end
  end

  defmodule UpdateParentGoal do
    @moduledoc """
    Updates the parent goal of a goal.
    """

    use TurboConnect.Mutation

    inputs do
      field :goal_id, :id, null: false
      field :parent_goal_id, :id, null: true
    end

    outputs do
      field :success, :boolean, null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Operately.Goals.lock_hierarchy()
      |> Steps.find_goal(inputs.goal_id)
      |> Steps.check_permissions(:can_edit)
      |> Steps.update_parent_goal(inputs.parent_goal_id)
      |> Steps.save_activity(:goal_reparent, fn changes ->
        %{
          company_id: changes.goal.company_id,
          space_id: changes.goal.group_id,
          goal_id: changes.goal.id,
          old_parent_goal_id: changes.goal.parent_goal_id,
          new_parent_goal_id: changes.updated_goal.parent_goal_id
        }
      end)
      |> Steps.commit()
      |> Steps.respond(fn _ -> %{success: true} end)
    end
  end

  defmodule UpdateSpace do
    @moduledoc """
    Moves a goal to a different space.
    """

    use TurboConnect.Mutation

    inputs do
      field :goal_id, :id, null: false
      field :space_id, :id, null: false
    end

    outputs do
      field :success, :boolean, null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_goal_for_access_change(inputs.goal_id)
      |> Steps.check_permissions(:has_full_access)
      |> Steps.check_idempotency(fn %{goal: goal} -> goal.group_id == inputs.space_id end)
      |> Steps.update_space(inputs.space_id)
      |> Steps.save_activity(:goal_space_updating, fn changes ->
        %{
          company_id: changes.goal.company_id,
          space_id: changes.updated_goal.group_id,
          goal_id: changes.goal.id,
          old_space_id: changes.goal.group_id
        }
      end)
      |> Steps.commit()
      |> Steps.respond(fn _ -> %{success: true} end)
    end
  end

  defmodule CreateTarget do
    @moduledoc """
    Creates a manual or KPI-backed target for a goal. Supply start_value, target_value, and unit for a manual target.
    For a KPI, supply kpi_id and baseline_entry_id plus either target_value or a signed percentage_change.
    """

    use TurboConnect.Mutation

    inputs do
      field :goal_id, :id, null: false
      field :name, :string, null: false
      field? :start_value, :float
      field? :target_value, :float
      field? :unit, :string
      field? :kpi_id, :id
      field? :baseline_entry_id, :id
      field? :percentage_change, :float
    end

    outputs do
      field :target_id, :id, null: false
      field :success, :boolean, null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_goal(inputs.goal_id)
      |> Steps.check_permissions(:can_edit)
      |> Steps.add_target(inputs)
      |> Steps.save_activity(:goal_target_adding, fn changes ->
        %{
          company_id: changes.goal.company_id,
          space_id: changes.goal.group_id,
          goal_id: changes.goal.id,
          target_name: if(is_nil(changes.added_target.baseline_period), do: changes.added_target.name)
        }
      end)
      |> Steps.commit()
      |> Steps.respond(fn changes ->
        %{success: true, target_id: changes.added_target.id}
      end)
    end
  end

  defmodule DeleteTarget do
    @moduledoc """
    Deletes a target from a goal.
    """

    use TurboConnect.Mutation

    inputs do
      field :goal_id, :id, null: false
      field :target_id, :id, null: false
    end

    outputs do
      field :success, :boolean, null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_goal(inputs.goal_id)
      |> Steps.check_permissions(:can_edit)
      |> Steps.find_target(inputs.target_id)
      |> Steps.delete_target()
      |> Steps.save_activity(:goal_target_deleting, fn changes ->
        %{
          company_id: changes.goal.company_id,
          space_id: changes.goal.group_id,
          goal_id: changes.goal.id,
          target_name: if(is_nil(changes.target.baseline_period), do: changes.target.name)
        }
      end)
      |> Steps.commit()
      |> Steps.respond(fn _ -> %{success: true} end)
    end
  end

  defmodule UpdateTarget do
    @moduledoc """
    Updates a goal target. For a KPI-backed target, omit the baseline entry to keep its saved reading.
    Supply either target_value or a signed percentage_change to change the objective.
    """

    use TurboConnect.Mutation

    inputs do
      field :goal_id, :id, null: false
      field :target_id, :id, null: false

      field? :name, :string, null: true
      field? :start_value, :float, null: true
      field? :target_value, :float, null: true
      field? :unit, :string, null: true
      field? :kpi_id, :id
      field? :baseline_entry_id, :id
      field? :percentage_change, :float
    end

    outputs do
      field :success, :boolean, null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_goal(inputs.goal_id)
      |> Steps.check_permissions(:can_edit)
      |> Steps.find_target(inputs.target_id)
      |> Steps.update_target(inputs)
      |> Steps.commit()
      |> Steps.respond(fn _ -> %{success: true} end)
    end
  end

  defmodule UpdateTargetValue do
    @moduledoc """
    Updates the current value of a manual goal target. Record KPI measurements with log_kpi_entry.
    """

    use TurboConnect.Mutation

    inputs do
      field :goal_id, :id, null: false
      field :target_id, :id, null: false
      field :value, :float, null: false
    end

    outputs do
      field :success, :boolean, null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_goal(inputs.goal_id)
      |> Steps.check_permissions(:can_edit)
      |> Steps.find_target(inputs.target_id)
      |> Steps.update_target_value(inputs.value)
      |> Steps.save_activity(:goal_target_updating, fn changes ->
        %{
          company_id: changes.goal.company_id,
          space_id: changes.goal.group_id,
          goal_id: changes.goal.id,
          target_name: changes.target.name,
          old_value: to_string(changes.target.value),
          new_value: to_string(changes.updated_target.value),
          unit: changes.updated_target.unit
        }
      end)
      |> Steps.commit()
      |> Steps.respond(fn _ -> %{success: true} end)
    end
  end

  defmodule UpdateTargetIndex do
    @moduledoc """
    Updates the order/index of a target within a goal.
    """

    use TurboConnect.Mutation

    inputs do
      field :goal_id, :id, null: false
      field :target_id, :id, null: false
      field :index, :integer, null: false
    end

    outputs do
      field :success, :boolean, null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_goal(inputs.goal_id)
      |> Steps.check_permissions(:can_edit)
      |> Steps.update_target_index(inputs.target_id, inputs.index)
      |> Steps.commit()
      |> Steps.respond(fn _ -> %{success: true} end)
    end
  end

  defmodule UpdateChampion do
    @moduledoc """
    Updates the champion of a goal.
    """

    use TurboConnect.Mutation

    inputs do
      field :goal_id, :id, null: false
      field :champion_id, :id, null: true
    end

    outputs do
      field :success, :boolean, null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_goal(inputs.goal_id)
      |> Steps.check_permissions(:has_full_access)
      |> Steps.validate_selected_company_members([inputs.champion_id])
      |> Steps.update_goal_champion(inputs.champion_id)
      |> Steps.save_activity(:goal_champion_updating, fn changes ->
        %{
          company_id: changes.goal.company_id,
          space_id: changes.goal.group_id,
          goal_id: changes.goal.id,
          old_champion_id: changes.goal.champion_id,
          new_champion_id: inputs.champion_id
        }
      end)
      |> Steps.commit()
      |> Steps.respond(fn _ -> %{success: true} end)
    end
  end

  defmodule UpdateReviewer do
    @moduledoc """
    Updates the reviewer of a goal.
    """

    use TurboConnect.Mutation

    inputs do
      field :goal_id, :id, null: false
      field :reviewer_id, :id, null: true
    end

    outputs do
      field :success, :boolean, null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_goal(inputs.goal_id)
      |> Steps.check_permissions(:has_full_access)
      |> Steps.validate_selected_company_members([inputs.reviewer_id])
      |> Steps.update_goal_reviewer(inputs.reviewer_id)
      |> Steps.save_activity(:goal_reviewer_updating, fn changes ->
        %{
          company_id: changes.goal.company_id,
          space_id: changes.goal.group_id,
          goal_id: changes.goal.id,
          old_reviewer_id: changes.goal.reviewer_id,
          new_reviewer_id: inputs.reviewer_id
        }
      end)
      |> Steps.commit()
      |> Steps.respond(fn _ -> %{success: true} end)
    end
  end

  defmodule UpdateAccessLevels do
    @moduledoc """
    Updates the access levels for a goal.
    """

    use TurboConnect.Mutation

    inputs do
      field :goal_id, :id, null: false
      field :access_levels, :access_levels, null: false
    end

    outputs do
      field :success, :boolean, null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_goal_for_access_change(inputs.goal_id)
      |> Steps.check_permissions(:has_full_access)
      |> Steps.update_access_levels(inputs.access_levels)
      # |> Steps.save_activity(:goal_access_levels_updated, fn changes ->
      #   %{
      #     company_id: changes.goal.company_id,
      #     space_id: changes.goal.group_id,
      #     goal_id: changes.goal.id,
      #     access_levels: inputs.access_levels
      #   }
      # end)
      |> Steps.commit()
      |> Steps.respond(fn _ -> %{success: true} end)
    end
  end

  defmodule ListAccessMembers do
    @moduledoc """
    Lists people with access to a goal.
    """

    use TurboConnect.Query

    inputs do
      field :goal_id, :id, null: false
    end

    outputs do
      field :people, list_of(:person), null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_goal(inputs.goal_id)
      |> Steps.check_permissions(:has_full_access)
      |> Steps.list_access_members()
      |> Steps.commit()
      |> Steps.respond(fn changes ->
        %{people: Serializer.serialize(changes.access_members, level: :essential)}
      end)
    end
  end

  defmodule CreateAccessMembers do
    @moduledoc """
    Gives access to a goal to specified members.
    """

    use TurboConnect.Mutation

    inputs do
      field :goal_id, :id, null: false
      field :members, list_of(:add_member_input), null: false
    end

    outputs do
      field :success, :boolean, null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_goal(inputs.goal_id)
      |> Steps.check_permissions(:has_full_access)
      |> Steps.validate_selected_company_members(Enum.map(inputs.members, & &1.id))
      |> Steps.add_access_members(inputs.members)
      |> Steps.commit()
      |> Steps.respond(fn _ -> %{success: true} end)
    end
  end

  defmodule UpdateAccessMember do
    @moduledoc """
    Updates the access level of a member for a goal.
    """

    use TurboConnect.Mutation

    inputs do
      field :goal_id, :id, null: false
      field :person_id, :id, null: false
      field :access_level, :access_options_int, null: false
    end

    outputs do
      field :success, :boolean, null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_goal(inputs.goal_id)
      |> Steps.check_permissions(:has_full_access)
      |> Steps.validate_selected_company_members([inputs.person_id])
      |> Steps.update_access_member(inputs.person_id, inputs.access_level)
      |> Steps.commit()
      |> Steps.respond(fn _ -> %{success: true} end)
    end
  end

  defmodule DeleteAccessMember do
    @moduledoc """
    Removes access to a goal from a member.
    """

    use TurboConnect.Mutation

    inputs do
      field :goal_id, :id, null: false
      field :person_id, :id, null: false
    end

    outputs do
      field :success, :boolean, null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_goal(inputs.goal_id)
      |> Steps.check_permissions(:has_full_access)
      |> Steps.remove_access_member(inputs.person_id)
      |> Steps.commit()
      |> Steps.respond(fn _ -> %{success: true} end)
    end
  end

  defmodule CountChildren do
    @moduledoc """
    Counts discussions, check-ins, and docs & files for a goal.
    """

    use TurboConnect.Query

    inputs do
      field :id, :id, null: false
    end

    outputs do
      field :children_count, :goal_children_count, null: false
    end

    def call(conn, inputs) do
      conn
      |> Steps.start_transaction()
      |> Steps.find_goal(inputs.id)
      |> Steps.check_permissions(:can_view)
      |> Steps.count_discussions()
      |> Steps.count_check_ins()
      |> Steps.count_docs_and_files()
      |> Steps.commit()
      |> Steps.respond(fn changes ->
        %{
          children_count: %{
            discussions_count: changes.discussions_count,
            check_ins_count: changes.check_ins_count,
            docs_and_files_count: changes.docs_and_files_count
          }
        }
      end)
    end
  end

  defmodule SharedMultiSteps do
    use Gettext, backend: OperatelyWeb.Gettext
    require Logger
    import Ecto.Query, only: [from: 2]
    alias Operately.Repo
    alias Operately.Messages.Message
    alias OperatelyWeb.Api.Goals.TargetInputs

    def start_transaction(conn) do
      Ecto.Multi.new()
      |> Ecto.Multi.put(:conn, conn)
      |> Ecto.Multi.put(:company_read_only, OperatelyWeb.Api.Helpers.company_read_only(conn))
      |> Ecto.Multi.run(:me, fn _repo, %{conn: conn} ->
        {:ok, conn.assigns.current_person}
      end)
    end

    def find_goal(multi, goal_id) do
      Ecto.Multi.run(multi, :goal, fn _repo, %{me: me} ->
        case Operately.Goals.Goal.get(me, id: goal_id, company_id: me.company_id, opts: [preload: [:access_context]]) do
          {:ok, goal} -> {:ok, goal}
          {:error, _} -> {:error, {:not_found, gettext("Goal not found")}}
        end
      end)
    end

    def find_goal_for_access_change(multi, goal_id) do
      # Lock the goal before checking access. If another request is moving the goal
      # or changing permissions, wait for it to finish so we use the current space
      # and don't rely on permissions the caller may have lost.
      multi
      |> Ecto.Multi.run(:locked_goal_id, fn repo, %{me: me} ->
        query = from g in Goal, where: g.id == ^goal_id and g.company_id == ^me.company_id, select: g.id, lock: "FOR UPDATE"

        case repo.one(query) do
          nil -> {:error, {:not_found, gettext("Goal not found")}}
          id -> {:ok, id}
        end
      end)
      |> find_goal(goal_id)
    end

    def validate_selected_company_members(multi, person_ids) do
      Ecto.Multi.run(multi, :company_members, fn _repo, %{me: me, goal: goal} ->
        if goal.company_id != me.company_id do
          {:error, :not_found}
        else
          case People.validate_active_company_members(goal.company_id, person_ids) do
            :ok -> {:ok, :valid}
            {:error, :invalid_company_member} -> {:error, :bad_request}
          end
        end
      end)
    end

    def check_permissions(multi, permission) do
      Ecto.Multi.run(multi, :permissions, fn _repo, %{goal: goal, company_read_only: company_read_only} ->
        Operately.Goals.Permissions.check(goal.request_info.access_level, permission, company_read_only: company_read_only)
      end)
    end

    def count_discussions(multi) do
      Ecto.Multi.run(multi, :discussions_count, fn _repo, %{goal: goal} ->
        query = from m in Operately.Messages.Message.published_goal_discussions(), where: m.goal_id == ^goal.id
        {:ok, Repo.aggregate(query, :count)}
      end)
    end

    def count_check_ins(multi) do
      Ecto.Multi.run(multi, :check_ins_count, fn _repo, %{goal: goal} ->
        count =
          from(u in Operately.Goals.Update, where: u.goal_id == ^goal.id)
          |> Repo.aggregate(:count)

        {:ok, count}
      end)
    end

    def count_docs_and_files(multi) do
      Ecto.Multi.run(multi, :docs_and_files_count, fn _repo, %{goal: goal, me: me} ->
        {:ok, Operately.ResourceHubs.count_visible_docs_and_files(goal, me)}
      end)
    end

    def list_access_members(multi) do
      Ecto.Multi.run(multi, :access_members, fn _repo, %{goal: goal} ->
        {:ok, Operately.Goals.list_goal_access_people(goal.id)}
      end)
    end

    def add_access_members(multi, members) do
      members = List.wrap(members)

      Ecto.Multi.run(multi, :added_access_members, fn _repo, %{goal: goal} ->
        context = goal.access_context

        bindings =
          members
          |> Enum.reject(fn member -> is_nil(member.id) end)
          |> Enum.map(fn member ->
            {:ok, binding} = Access.bind_person(context, member.id, member.access_level)
            binding
          end)

        {:ok, bindings}
      end)
    end

    def update_access_member(multi, person_id, access_level) do
      Ecto.Multi.run(multi, :updated_access_member, fn _repo, %{goal: goal} ->
        context = goal.access_context
        Access.bind_person(context, person_id, access_level)
      end)
    end

    def remove_access_member(multi, person_id) do
      Ecto.Multi.run(multi, :removed_access_member, fn _repo, %{goal: goal} ->
        context = goal.access_context
        Access.unbind_person(context, person_id)
      end)
    end

    def save_activity(multi, activity_type, callback) do
      Ecto.Multi.merge(multi, fn changes ->
        Operately.Activities.insert_sync(Ecto.Multi.new(), changes.me.id, activity_type, fn _ -> callback.(changes) end)
      end)
    end

    def update_goal_name(multi, new_name) do
      multi
      |> Ecto.Multi.update(:updated_goal, fn %{goal: goal} ->
        Operately.Goals.Goal.changeset(goal, %{name: new_name})
      end)
      |> Operately.Search.IndexUpdates.enqueue(:search_goal, "goal", fn changes -> changes.updated_goal.id end)
      |> Operately.Search.CoreWorkIndexUpdates.enqueue_goal(fn changes -> changes.updated_goal.id end)
    end

    def update_goal_description(multi, new_description) do
      multi
      |> Ecto.Multi.update(:updated_goal, fn %{me: me, goal: goal} ->
        Operately.Goals.Goal.changeset(goal, %{description: new_description})
        |> Operately.Blobs.Attachments.track(me)
      end)
      |> Operately.Search.IndexUpdates.enqueue(:search_goal, "goal", fn changes -> changes.updated_goal.id end)
      |> Operately.Search.CoreWorkIndexUpdates.enqueue_goal(fn changes -> changes.updated_goal.id end)
    end

    def update_access_levels(multi, access_levels) do
      multi
      |> Ecto.Multi.run(:updated_company_binding, fn _repo, %{goal: goal} ->
        update_goal_binding(goal, :company, [company_id: goal.company_id, tag: :standard], %{access_level: access_levels.company})
      end)
      |> Ecto.Multi.run(:updated_space_binding, fn _repo, %{goal: goal} ->
        update_goal_binding(goal, :space, [group_id: goal.group_id, tag: :standard], %{access_level: access_levels.space})
      end)
    end

    defp update_goal_binding(goal, kind, group_attrs, changes) do
      with %Access.Group{} = group <- Access.get_group(group_attrs),
           %Binding{} = binding <- Access.get_binding(context_id: goal.access_context.id, group_id: group.id) do
        Access.update_binding(binding, changes)
      else
        nil ->
          Logger.warning("Missing #{kind} binding for goal #{goal.id}")
          {:error, :not_found}
      end
    end

    def update_goal_due_date(multi, new_due_date) do
      Ecto.Multi.update(multi, :updated_goal, fn %{goal: goal} ->
        cond do
          new_due_date == nil && goal.timeframe == nil ->
            Operately.Goals.Goal.changeset(goal, %{timeframe: nil})

          goal.timeframe == nil ->
            Operately.Goals.Goal.changeset(goal, %{
              timeframe: %{
                contextual_start_date: nil,
                contextual_end_date: new_due_date
              }
            })

          true ->
            Operately.Goals.Goal.changeset(goal, %{
              timeframe: %{
                contextual_start_date: goal.timeframe.contextual_start_date,
                contextual_end_date: new_due_date
              }
            })
        end
      end)
    end

    def update_goal_start_date(multi, new_start_date) do
      Ecto.Multi.update(multi, :updated_goal, fn %{goal: goal} ->
        cond do
          new_start_date == nil && goal.timeframe == nil ->
            Operately.Goals.Goal.changeset(goal, %{timeframe: nil})

          goal.timeframe == nil ->
            Operately.Goals.Goal.changeset(goal, %{
              timeframe: %{
                contextual_start_date: new_start_date,
                contextual_end_date: nil
              }
            })

          true ->
            Operately.Goals.Goal.changeset(goal, %{
              timeframe: %{
                contextual_start_date: new_start_date,
                contextual_end_date: goal.timeframe.contextual_end_date
              }
            })
        end
      end)
    end

    def update_parent_goal(multi, parent_goal_id) do
      multi
      |> Ecto.Multi.run(:parent_goal, fn _repo, %{goal: goal, me: me} ->
        if parent_goal_id, do: Goal.get(me, id: parent_goal_id, company_id: goal.company_id), else: {:ok, nil}
      end)
      |> Ecto.Multi.run(:validate_parent_goal, fn _repo, %{goal: goal, parent_goal: parent_goal} ->
        Operately.Goals.validate_parent_goal(goal, parent_goal)
      end)
      |> Ecto.Multi.update(:updated_goal, fn %{goal: goal, parent_goal: parent_goal} ->
        Goal.changeset(goal, %{parent_goal_id: parent_goal && parent_goal.id})
      end)
    end

    def update_space(multi, space_id) do
      multi
      |> Ecto.Multi.run(:destination_space, fn _repo, %{goal: goal, me: me} ->
        Operately.Groups.Group.get(me, id: space_id, company_id: goal.company_id)
      end)
      |> Ecto.Multi.run(:destination_permissions, fn _repo, %{destination_space: space, company_read_only: read_only} ->
        Operately.Groups.Permissions.check(space.request_info.access_level, :can_edit, company_read_only: read_only)
      end)
      |> Ecto.Multi.update(:updated_goal, fn %{goal: goal} ->
        Operately.Goals.Goal.changeset(goal, %{group_id: space_id})
      end)
      |> move_space_binding(space_id, :space, :standard)
      |> move_space_binding(space_id, :space_managers, :full_access)
      |> Operately.Search.IndexUpdates.enqueue(:search_goal, "goal", fn changes -> changes.updated_goal.id end)
      |> Operately.Search.CoreWorkIndexUpdates.enqueue_goal(fn changes -> changes.updated_goal.id end)
    end

    defp move_space_binding(multi, space_id, kind, tag) do
      Ecto.Multi.run(multi, {:move_binding, tag}, fn _repo, %{goal: goal} ->
        case Access.get_group(group_id: space_id, tag: tag) do
          nil ->
            Logger.warning("Missing #{kind} access group for destination space #{space_id} when moving goal #{goal.id}")
            {:error, :not_found}

          destination ->
            update_goal_binding(goal, kind, [group_id: goal.group_id, tag: tag], %{group_id: destination.id})
        end
      end)
    end

    def update_goal_champion(multi, champion_id) do
      multi
      |> Ecto.Multi.update(:updated_goal, fn %{goal: goal} ->
        Goal.changeset(goal, %{champion_id: champion_id})
      end)
      |> Ecto.Multi.run(:remove_previous_access_binding, fn _repo, %{goal: goal} ->
        case goal.champion_id do
          nil -> {:ok, nil}
          _ -> Operately.Access.unbind_person(goal.access_context, goal.champion_id, :champion)
        end
      end)
      |> Ecto.Multi.run(:add_new_access_binding, fn _repo, %{goal: goal} ->
        case champion_id do
          nil -> {:ok, nil}
          _ -> Access.bind_person(goal.access_context, champion_id, Binding.full_access(), :champion)
        end
      end)
    end

    def update_goal_reviewer(multi, reviewer_id) do
      multi
      |> Ecto.Multi.update(:updated_goal, fn %{goal: goal} ->
        Goal.changeset(goal, %{reviewer_id: reviewer_id})
      end)
      |> Ecto.Multi.run(:remove_previous_access_binding, fn _repo, %{goal: goal} ->
        case goal.reviewer_id do
          nil -> {:ok, nil}
          _ -> Access.unbind_person(goal.access_context, goal.reviewer_id, :reviewer)
        end
      end)
      |> Ecto.Multi.run(:add_new_access_binding, fn _repo, %{goal: goal} ->
        case reviewer_id do
          nil -> {:ok, nil}
          _ -> Access.bind_person(goal.access_context, reviewer_id, Binding.full_access(), :reviewer)
        end
      end)
    end

    def add_target(multi, inputs) do
      Ecto.Multi.run(multi, :added_target, fn repo, %{goal: goal, me: me} ->
        target = %Target{goal_id: goal.id, index: Goal.target_count(goal) + 1}
        with {:ok, changeset} <- TargetInputs.changeset(me, target, inputs), do: repo.insert(changeset)
      end)
    end

    def find_target(multi, target_id) do
      Ecto.Multi.run(multi, :target, fn repo, %{goal: goal, me: me} ->
        # Editors can also remove or replace a deleted source without reading its old baseline.
        targets = from t in Operately.Goals.visible_targets(me), or_where: is_nil(t.kpi_id)

        case repo.one(from t in targets, where: t.id == ^target_id and t.goal_id == ^goal.id, lock: "FOR UPDATE") do
          nil -> {:error, {:not_found, gettext("Target not found")}}
          target -> {:ok, target}
        end
      end)
    end

    def update_target_index(multi, target_id, index) do
      Ecto.Multi.merge(multi, fn %{goal: goal, me: me} ->
        visible_ids = from t in Operately.Goals.visible_targets(me), select: t.id

        # Lock siblings in the same order for every reorder, then apply the viewer's move.
        rows =
          from(t in Target, where: t.goal_id == ^goal.id, order_by: t.id, lock: "FOR UPDATE", select: {t, t.id in subquery(visible_ids)})
          |> Repo.all()
          |> Enum.sort_by(fn {t, _visible} -> t.index end)

        visible = for {target, true} <- rows, do: target

        case Enum.find(visible, &(&1.id == target_id)) do
          nil ->
            Ecto.Multi.error(Ecto.Multi.new(), :target, {:not_found, gettext("Target not found")})

          target ->
            reordered = List.insert_at(List.delete(visible, target), index, target)
            replacements = Map.new(Enum.zip(Enum.map(visible, & &1.id), reordered))

            rows
            |> Enum.with_index(1)
            |> Enum.reduce(Ecto.Multi.new(), fn {{slot, _visible}, position}, updates ->
              item = Map.get(replacements, slot.id, slot)
              Ecto.Multi.update(updates, {:update_target_index, item.id}, Target.changeset(item, %{index: position}))
            end)
        end
      end)
    end

    def get_discussions(multi, include_my_drafts) do
      Ecto.Multi.run(multi, :discussions, fn repo, %{goal: goal, me: me} ->
        draft_author = if include_my_drafts, do: me
        messages = Message.for_goal(goal.id, draft_author) |> repo.all() |> repo.preload(:author)
        {:ok, Message.load_comments_count(messages)}
      end)
    end

    def delete_target(multi) do
      Ecto.Multi.delete(multi, :deleted_target, fn %{target: target} -> target end)
    end

    def update_target(multi, attrs) do
      Ecto.Multi.run(multi, :updated_target, fn repo, %{target: target, me: me} ->
        with {:ok, changeset} <- TargetInputs.changeset(me, target, attrs), do: repo.update(changeset)
      end)
    end

    def find_potential_parent_goals(multi, query) do
      Ecto.Multi.run(multi, :goals, fn _repo, %{goal: goal} ->
        {:ok, Goal.search_potential_parent_goals(goal, goal.request_info.requester, query)}
      end)
    end

    def update_target_value(multi, value) do
      Ecto.Multi.run(multi, :updated_target, fn
        repo, %{target: %Target{baseline_period: nil} = target} -> repo.update(Target.changeset(target, %{value: value}))
        _, _ -> {:error, :bad_request}
      end)
    end

    def check_idempotency(multi, check_fn) do
      Ecto.Multi.run(multi, :idempotency_check, fn _repo, changes ->
        if check_fn.(changes) do
          {:error, :idempotent}
        else
          {:ok, nil}
        end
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

    defp handle_error(reason) do
      case reason do
        {:error, _failed_operation, {:not_found, message}, _changes} ->
          {:error, :not_found, message}

        {:error, :updated_goal, %Ecto.Changeset{}, _changes} ->
          {:error, :bad_request}

        {:error, _failed_operation, :not_found, _changes} ->
          {:error, :not_found}

        {:error, _failed_operation, :forbidden, _changes} ->
          {:error, :forbidden}

        {:error, _failed_operation, :bad_request, _changes} ->
          {:error, :bad_request}

        {:error, operation, %Ecto.Changeset{errors: [{_field, error} | _]}, _changes} when operation in [:added_target, :updated_target] ->
          {:error, :bad_request, Operately.I18n.ValidationErrors.translate(error)}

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
