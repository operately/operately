defmodule Operately.AsyncPublishing.ScheduledPostPublishing do
  import Ecto.Query, only: [from: 2]
  alias Ecto.Multi
  alias Operately.Goals.{CheckInTargets, Goal, Update}
  alias Operately.Repo
  alias Operately.Activities
  alias Operately.Search.IndexUpdates

  def run("project_check_in", id) do
    check_in = Repo.get(Operately.Projects.CheckIn, id)
    if check_in && check_in.state == :scheduled do
      project = Repo.get!(Operately.Projects.Project, check_in.project_id)

      next_check_in = Operately.Time.calculate_next_weekly_check_in(
        project.next_check_in_scheduled_at,
        DateTime.utc_now()
      )

      Multi.new()
      |> Multi.update(:check_in, Operately.Projects.CheckIn.changeset(check_in, %{state: :published, scheduled_at: nil}))
      |> Multi.update(:project, fn changes ->
        Operately.Projects.Project.changeset(project, %{
          last_check_in_id: changes.check_in.id,
          last_check_in_status: changes.check_in.status,
          next_check_in_scheduled_at: next_check_in
        })
      end)
      |> Activities.insert_sync(check_in.author_id, :project_check_in_submitted, fn changes ->
        %{
          company_id: project.company_id,
          space_id: project.group_id,
          project_id: project.id,
          check_in_id: changes.check_in.id
        }
      end)
      |> IndexUpdates.enqueue(:search_project_check_in, "project_check_in", check_in.id)
      |> Repo.transaction()
      |> Repo.extract_result(:check_in)
      |> case do
        {:ok, updated_check_in} ->
          OperatelyWeb.Api.Subscriptions.AssignmentsCount.broadcast(person_id: updated_check_in.author_id)
          {:ok, updated_check_in}

        error ->
          error
      end
    else
      {:ok, :skipped}
    end
  end

  def run("goal_update", id) do
    Multi.new()
    |> Multi.run(:scheduled, fn repo, _ ->
      case repo.one(from u in Update, where: u.id == ^id and u.state == :scheduled, lock: "FOR UPDATE") do
        nil -> {:error, :skipped}
        update -> {:ok, update}
      end
    end)
    |> Multi.merge(fn %{scheduled: update} -> publish_goal_update(update) end)
    |> Repo.transaction()
    |> case do
      {:ok, %{update: published}} ->
        OperatelyWeb.Api.Subscriptions.AssignmentsCount.broadcast(person_id: published.author_id)
        {:ok, published}

      {:error, :scheduled, :skipped, _} -> {:ok, :skipped}
      {:error, _step, reason, _} -> {:error, reason}
    end
  end

  def run("message", id), do: Operately.Operations.DiscussionPublishing.run(:system, id)

  defp publish_goal_update(update) do
    goal = Repo.get!(Goal, update.goal_id) |> Repo.preload(:targets)

    Multi.new()
    |> Multi.update(:update, Update.changeset(update, %{state: :published, scheduled_at: nil}))
    |> Multi.merge(fn %{update: published} -> CheckInTargets.apply_manual_values(goal.targets, published.targets) end)
    |> Multi.update(:goal, fn changes ->
      Goal.changeset(goal, %{
        next_update_scheduled_at: Operately.Time.calculate_next_monthly_check_in(goal.next_update_scheduled_at, DateTime.utc_now()),
        last_check_in_id: changes.update.id,
        last_update_status: changes.update.status
      })
    end)
    |> Activities.insert_sync(update.author_id, :goal_check_in, fn changes ->
      %{
        company_id: goal.company_id,
        space_id: goal.group_id,
        goal_id: goal.id,
        update_id: changes.update.id,
        old_timeframe: goal.timeframe,
        new_timeframe: Operately.Goals.Update.timeframe(changes.update)
      }
    end)
    |> IndexUpdates.enqueue(:search_goal_check_in, "goal_check_in", update.id)
  end
end
