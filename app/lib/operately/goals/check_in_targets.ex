defmodule Operately.Goals.CheckInTargets do
  @moduledoc """
  Captures KPI readings when a check-in is published and limits historical
  readings to viewers who still have access to the original KPI.
  """

  import Ecto.Changeset, only: [get_field: 2, put_embed: 3]
  import Ecto.Query
  alias Operately.{Goals, Repo}
  alias Operately.Goals.{Goal, Update}
  alias Operately.Goals.Update.Target
  alias Operately.People.Person

  def capture(changeset) do
    repo = changeset.repo
    goal_id = get_field(changeset, :goal_id)

    measured =
      from(t in Goals.targets_with_current_values(:system),
        join: k in assoc(t, :kpi),
        join: s in assoc(k, :space),
        where: t.goal_id == ^goal_id and not is_nil(t.baseline_period),
        where: s.company_id == as(:target_goal).company_id,
        order_by: [t.index, t.id]
      )
      |> repo.all()
      |> Enum.map(&struct(Target, Map.from_struct(&1)))

    if measured == [] do
      changeset
    else
      manual = Enum.reject(get_field(changeset, :targets), &measured?/1)
      put_embed(changeset, :targets, Enum.sort_by(manual ++ measured, & &1.index))
    end
  end

  # Check both the published snapshot and the live target before applying a manual edit.
  def apply_manual_values(targets, snapshots) do
    values = Map.new(Enum.reject(snapshots, &measured?/1), &{&1.id, &1.value})

    Enum.reduce(targets, Ecto.Multi.new(), fn target, multi ->
      if not measured?(target) and Map.has_key?(values, target.id) do
        Ecto.Multi.update(multi, {:target, target.id}, Goals.Target.changeset(target, %{value: Map.fetch!(values, target.id)}))
      else
        multi
      end
    end)
  end

  def measured?(target), do: not is_nil(target.baseline_period)

  def visible_targets(%Update{} = update) do
    Enum.filter(update.targets || [], fn t -> not measured?(t) or Map.has_key?(update.visible_kpis, t.kpi_id) end)
  end

  def load_last_check_in_visibility(%Goal{last_update: %Update{} = update} = goal, %Person{} = person) do
    %{goal | last_update: load_visibility(update, person)}
  end

  def load_last_check_in_visibility(%Goal{} = goal, _person), do: goal

  def load_last_check_in_visibility(goals, person) when is_list(goals) do
    updates = for %{last_update: %Update{} = update} <- goals, do: update
    visible = updates |> load_visibility(person) |> Map.new(&{&1.id, &1})
    Enum.map(goals, fn goal -> %{goal | last_update: Map.get(visible, goal.last_check_in_id, goal.last_update)} end)
  end

  def load_visibility(%Update{} = update, person) do
    [update] = load_visibility([update], person)
    update
  end

  def load_visibility(updates, %Person{} = person) when is_list(updates) do
    ids = for update <- updates, t <- update.targets || [], measured?(t), do: t.kpi_id

    case ids do
      [] -> updates
      _ ->
        visible =
          from(k in Goals.visible_kpis(person), where: k.id in ^Enum.uniq(ids), select: {k.id, map(k, [:id, :name, :space_id])})
          |> Repo.all()
          |> Map.new()

        Enum.map(updates, &%{&1 | visible_kpis: visible})
    end
  end
end
