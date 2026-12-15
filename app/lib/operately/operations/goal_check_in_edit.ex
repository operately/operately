defmodule Operately.Operations.GoalCheckInEdit do
  alias Ecto.Multi
  alias Operately.{Repo, Activities, Time}
  alias Operately.Drafts
  alias Operately.Goals.{CheckInTargets, Goal, Update}
  alias Operately.Notifications.SubscriptionList
  alias Operately.Search.IndexUpdates

  @doc """
  Edits only the message, preserving progress and publishing settings while retaining normal edit side effects.
  """
  def run_content_edit(author, goal, check_in, content) do
    run(author, goal, check_in, %{content: content, content_only: true, new_target_values: [], checklist: []})
  end

  @doc """
  Applies a check-in edit, including publishing settings and progress changes when full editing is allowed.
  """
  def run(author, goal, check_in, attrs) do
    with :ok <- Operately.Scheduling.validate_scheduled_at(attrs[:scheduled_at]) do
      Multi.new()
      |> set_if_full_edit_allowed(goal, check_in, attrs)
      |> update_check_in(author, check_in, attrs)
      |> maybe_update_targets(goal.targets, attrs.new_target_values)
      |> maybe_update_checks(goal.checks, attrs.checklist || [])
      |> update_subscriptions(attrs.content)
      |> maybe_update_goal(goal, attrs)
      |> record_activity(author, goal, check_in)
      |> handle_oban_jobs(check_in, attrs)
      |> IndexUpdates.enqueue(:search_goal_check_in, "goal_check_in", fn changes -> changes.check_in.id end)
      |> Repo.transaction()
      |> case do
        {:ok, %{check_in: saved}} -> {:ok, saved}
        {:error, :check_in, %{errors: [state: {_, [stale: true]}]}, _} -> {:error, :stale_state}
        {:error, _step, reason, _} -> {:error, reason}
      end
      |> broadcast_if_published(author)
    end
  end

  #
  # Edits to the status, timeframe, and targets are allowed within 3 days of the
  # check-in being created and only if it is the latest check-in.
  # Otherwise, only the message can be edited.
  #
  defp set_if_full_edit_allowed(multi, _goal, _check_in, %{content_only: true}) do
    Multi.put(multi, :full_edit_allowed, false)
  end

  defp set_if_full_edit_allowed(multi, goal, check_in, _attrs) do
    edit_start = Drafts.display_date(check_in)
    edit_deadline = DateTime.add(edit_start, 3, :day)

    is_latest = goal.last_check_in_id == check_in.id
    is_in_edit_deadline = DateTime.compare(Time.utc_datetime_now(), edit_deadline) == :lt

    Multi.put(multi, :full_edit_allowed, unpublished?(check_in.state) or (is_latest and is_in_edit_deadline))
  end

  defp update_check_in(multi, author, check_in, attrs) do
    Multi.update(multi, :check_in, fn changes ->
      changeset =
        if changes.full_edit_allowed do
          changeset_attrs =
            %{
              status: attrs.status,
              message: attrs.content,
              state: state(check_in, attrs),
              scheduled_at: scheduled_at(check_in, attrs)
            }
            |> put_progress(attrs, check_in)
            |> put_timeframe(check_in.goal, attrs)

          Update.changeset(check_in, changeset_attrs)
        else
          Update.changeset(check_in, %{
            message: attrs.content,
            state: state(check_in, attrs)
          })
        end

      # A scheduled worker or another editor may already have published the draft.
      put_in(changeset.filters[:state], check_in.state)
      |> Operately.Blobs.Attachments.track(author)
    end, stale_error_field: :state)
  end

  defp maybe_update_targets(multi, _targets, values) when values in [nil, []], do: multi

  defp maybe_update_targets(multi, targets, _values) do
    Multi.merge(multi, fn changes ->
      if changes.full_edit_allowed and changes.check_in.state == :published do
        CheckInTargets.apply_manual_values(targets, changes.check_in.targets)
      else
        # no-op
        Multi.new()
      end
    end)
  end

  defp maybe_update_checks(multi, checks, checklist) do
    Multi.merge(multi, fn changes ->
      if changes.full_edit_allowed and changes.check_in.state == :published do
        update_checks(checks, checklist)
      else
        # no-op
        Multi.new()
      end
    end)
  end

  defp update_checks(checks, checklist) do
    Enum.reduce(checklist, Multi.new(), fn item, multi ->
      check = Enum.find(checks, fn check -> check.id == item.id end)

      if check do
        changeset = Operately.Goals.Check.changeset(check, %{completed: item.completed, index: item.index})
        Multi.update(multi, "update-check-#{check.id}", changeset)
      else
        multi
      end
    end)
  end

  defp update_subscriptions(multi, content) do
    multi
    |> Multi.run(:subscription_list, fn _, changes ->
      SubscriptionList.get(:system,
        parent_id: changes.check_in.id,
        opts: [
          preload: :subscriptions
        ]
      )
    end)
    |> Operately.Operations.Notifications.Subscription.update_mentioned_people(content)
  end

  defp maybe_update_goal(multi, goal, attrs) do
    Multi.update(multi, :goal, fn changes ->
      cond do
        unpublished?(changes.check_in.state) ->
          Goal.changeset(goal, %{})

        changes.full_edit_allowed and changes.check_in.state == :published ->
          Goal.changeset(goal, %{last_check_in_id: changes.check_in.id, last_update_status: changes.check_in.status} |> put_timeframe(goal, attrs))

        true ->
          Goal.changeset(goal, %{})
      end
    end)
  end

  defp record_activity(multi, author, goal, check_in) do
    Multi.merge(multi, fn changes ->
      cond do
        unpublished?(check_in.state) and unpublished?(changes.check_in.state) ->
          Multi.new()

        unpublished?(check_in.state) and changes.check_in.state == :published ->
          Activities.insert_sync(Multi.new(), author.id, :goal_check_in, fn _ ->
            %{
              company_id: goal.company_id,
              space_id: goal.group_id,
              goal_id: goal.id,
              update_id: changes.check_in.id,
              old_timeframe: goal.timeframe,
              new_timeframe: Update.timeframe(changes.check_in)
            }
          end)

        true ->
          Activities.insert_sync(Multi.new(), author.id, :goal_check_in_edit, fn _ ->
            old_timeframe = Update.timeframe(check_in)
            new_timeframe = Update.timeframe(changes.check_in)

            %{
              company_id: goal.company_id,
              goal_id: goal.id,
              check_in_id: changes.check_in.id,
              old_timeframe: old_timeframe,
              new_timeframe: new_timeframe
            }
          end)
      end
    end)
  end

  #
  # Helpers
  #

  defp put_progress(changes, attrs, check_in) do
    changes = if is_nil(attrs.new_target_values), do: changes, else: Map.put(changes, :targets, encode_new_target_values(attrs.new_target_values, check_in))
    if is_nil(attrs.checklist), do: changes, else: Map.put(changes, :checks, attrs.checklist)
  end

  defp put_timeframe(changes, goal, attrs) do
    if Map.has_key?(attrs, :due_date), do: Map.put(changes, :timeframe, to_timeframe(goal, attrs.due_date)), else: changes
  end

  defp encode_new_target_values(new_target_values, check_in) do
    values = Map.new(new_target_values, &{&1["id"], &1["value"]})

    for target <- check_in.targets, CheckInTargets.measured?(target) or Map.has_key?(values, target.id) do
      snapshot = Map.from_struct(target)
      if CheckInTargets.measured?(target), do: snapshot, else: %{snapshot | value: Map.fetch!(values, target.id)}
    end
  end

  defp state(check_in, attrs) do
    cond do
      not is_nil(attrs[:state]) -> attrs[:state]
      not is_nil(attrs[:scheduled_at]) -> :scheduled
      true -> check_in.state
    end
  end

  defp scheduled_at(check_in, attrs) do
    cond do
      not is_nil(attrs[:scheduled_at]) -> attrs[:scheduled_at]
      attrs[:state] in [:draft, :published] -> nil
      true -> check_in.scheduled_at
    end
  end

  defp handle_oban_jobs(multi, _check_in, %{content_only: true}), do: multi

  defp handle_oban_jobs(multi, check_in, attrs) do
    new_state = state(check_in, attrs)
    new_time = scheduled_at(check_in, attrs)

    if scheduled?(check_in.state) or scheduled?(new_state) do
      multi
      |> Multi.delete_all(:delete_oban_job, fn _ ->
        import Ecto.Query

        from j in Oban.Job,
          where: j.worker == "Operately.AsyncPublishing.Worker",
          where: fragment("args->>'type' = ?", "goal_update"),
          where: fragment("args->>'id' = ?", ^check_in.id)
      end)
      |> Multi.run(:insert_oban_job, fn _repo, changes ->
        if scheduled?(new_state) and not is_nil(new_time) do
          Operately.AsyncPublishing.Worker.new(
            %{"type" => "goal_update", "id" => changes.check_in.id},
            scheduled_at: new_time
          )
          |> Oban.insert()
        else
          {:ok, nil}
        end
      end)
    else
      multi
    end
  end

  # Widen to atom() so Dialyzer accepts :scheduled before call sites create those values.
  @spec unpublished?(atom()) :: boolean()
  defp unpublished?(state), do: state != :published

  @spec scheduled?(atom()) :: boolean()
  defp scheduled?(state), do: state == :scheduled

  defp to_timeframe(goal, due_date) do
    if due_date == nil do
      nil
    else
      contextual_start_date = %{
        date_type: :day,
        value: Calendar.strftime(goal.inserted_at, "%b %d, %Y"),
        date: goal.inserted_at
      }

      %{
        contextual_start_date: contextual_start_date,
        contextual_end_date: due_date
      }
    end
  end

  defp broadcast_if_published({:ok, check_in}, author) do
    if check_in.state == :published do
      OperatelyWeb.Api.Subscriptions.AssignmentsCount.broadcast(person_id: author.id)
    end

    {:ok, check_in}
  end

  defp broadcast_if_published(error, _author), do: error
end
