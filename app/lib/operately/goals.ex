defmodule Operately.Goals do
  import Ecto.Query, warn: false

  alias Operately.Repo
  alias Operately.Goals.{Goal, Target}
  alias Operately.Kpis.KpiEntry
  alias Operately.People.Person
  alias Operately.Access.Fetch
  alias Operately.Access.Binding

  @goal_actions [
    "goal_check_in",
    "goal_check_in_acknowledgement",
    "goal_check_in_commented",
    "goal_check_in_edit",
    "goal_closing",
    "goal_retrospective_acknowledged",
    "goal_created",
    "goal_discussion_creation",
    "goal_editing",
    "goal_reopening",
    "goal_timeframe_editing",
    "goal_reparent",
    "goal_name_changed",
    "goal_description_changed",
    "goal_due_date_changed",
    "goal_champion_updating",
    "goal_reviewer_updating",
    "goal_due_date_updating",
    "goal_start_date_updating",
    "goal_name_updating",
    "goal_space_updating",
    "goal_target_adding",
    "goal_target_deleting",
    "goal_target_updating",
    "goal_check_adding",
    "goal_check_removing",
    "goal_check_toggled"
  ]

  def goal_actions, do: @goal_actions

  def list_goals do
    Repo.all(Goal)
  end

  def list_goals(filter) do
    from(goal in Goal)
    |> apply_if(filter.space_id, fn query ->
      from(goal in query, where: goal.group_id == ^filter.space_id)
    end)
    |> apply_if(filter.company_id, fn query ->
      from(goal in query, where: goal.company_id == ^filter.company_id)
    end)
    |> Repo.all()
  end

  defp apply_if(query, condition, fun) do
    if condition, do: fun.(query), else: query
  end

  def get_goal(id), do: Repo.get(Goal, id)
  def get_goal!(id), do: Repo.get_by_id(Goal, id)

  defdelegate create_goal(creator, attrs), to: Operately.Operations.GoalCreation, as: :run

  def update_goal(%Goal{} = goal, attrs) do
    goal
    |> Goal.changeset(attrs)
    |> Operately.Blobs.Attachments.track(nil)
    |> Repo.update()
  end

  defdelegate delete_goal(goal), to: Operately.Operations.GoalDeleting, as: :run

  def change_goal(%Goal{} = goal, attrs \\ %{}) do
    Goal.changeset(goal, attrs)
  end

  def get_role(%Goal{} = goal, person) do
    cond do
      goal.champion_id == person.id -> :champion
      goal.reviewer_id == person.id -> :reviewer
      true -> nil
    end
  end

  def get_target(id), do: Repo.get(Target, id)

  # Goal access alone does not grant access to a baseline copied from another space.
  def visible_targets(:system), do: Target

  def visible_targets(%Person{} = person) do
    kpi_ids = from k in visible_kpis(person), select: k.id
    from t in Target, where: is_nil(t.baseline_period) or t.kpi_id in subquery(kpi_ids)
  end

  def visible_targets(_requester), do: from(t in Target, where: false)

  def visible_kpis(%Person{} = person) do
    from(k in Operately.Kpis.Kpi, join: s in assoc(k, :space), as: :space, where: s.company_id == ^person.company_id)
    |> Operately.Access.Filters.filter_by_view_access(person.id, named_binding: :space)
  end

  @doc """
  Preloads visible goal targets for display. An open KPI-backed target reads its
  value and period from the latest reading. Closed goals use the reading
  captured at closure. A missing reading is returned as nil in either case.
  """
  def targets_with_current_values(person) do
    latest = from e in latest_target_reading(), select: %{value: e.value, period: e.period}

    from t in visible_targets(person), as: :target,
      join: g in assoc(t, :goal), as: :target_goal,
      left_lateral_join: reading in subquery(latest), on: is_nil(g.closed_at),
      select_merge: %{
        value: fragment("""
        CASE WHEN ? IS NULL THEN ?
             WHEN ? IS NOT NULL THEN ?
             ELSE ? END
        """, t.baseline_period, t.value, g.closed_at, t.closing_value, reading.value),
        reading_period: fragment("CASE WHEN ? IS NULL THEN ? ELSE ? END", g.closed_at, reading.period, t.closing_period)
      }
  end

  def targets_with_kpi_sources(person) do
    from t in targets_with_current_values(person),
      left_join: k in assoc(t, :kpi),
      select_merge: %{kpi_name: k.name, kpi_space_id: k.space_id}
  end

  @doc "Copies each measured target's latest value and period in a single update when closing its goal."
  def capture_closing_readings_query(goal_id) do
    latest_id = from e in latest_target_reading(), select: e.id

    from t in measured_targets_for_closure(goal_id),
      join: e in KpiEntry, on: e.kpi_id == t.kpi_id,
      where: e.id == subquery(latest_id),
      update: [set: [closing_value: e.value, closing_period: e.period]]
  end

  def measured_targets_for_closure(goal_id) do
    # Reordering locks sibling targets by ID. Take the same locks in that order
    # before writing any readings, both when closing and when reopening.
    locked_ids =
      from t in Target, where: t.goal_id == ^goal_id and not is_nil(t.baseline_period),
        order_by: t.id, lock: "FOR UPDATE", select: t.id

    from t in Target, as: :target, where: t.id in subquery(locked_ids)
  end

  defp latest_target_reading do
    from e in KpiEntry,
      where: e.kpi_id == parent_as(:target).kpi_id,
      order_by: [desc: e.period, desc: e.inserted_at, desc: e.id],
      limit: 1
  end

  def list_targets(goal_id) do
    from(target in Target, where: target.goal_id == ^goal_id, order_by: target.index)
    |> Repo.all()
  end

  def create_target(attrs) do
    %Target{}
    |> Target.changeset(attrs)
    |> Repo.insert()
  end

  def update_target(%Target{} = target, attrs) do
    target
    |> Target.changeset(attrs)
    |> Repo.update()
  end

  def outdated?(goal) do
    if goal.next_update_scheduled_at do
      today = Date.utc_today()
      update_day = DateTime.to_date(goal.next_update_scheduled_at)
      update_missed_by = Date.diff(today, update_day)

      cond do
        goal.closed_at != nil -> false
        update_missed_by > 3 -> true
        true -> false
      end
    else
      true
    end
  end

  def list_goal_contributors(goal_id, requester: requester) when is_binary(goal_id) do
    initial_query = goal_contribs_initial_query(goal_id, requester)
    recursive_query = from(g in Goal, join: parent in "goal_tree", on: g.parent_goal_id == parent.id)

    goal_tree_query = union_all(initial_query, ^recursive_query)

    {"goal_tree", Goal}
    |> recursive_ctes(true)
    |> with_cte("goal_tree", as: ^goal_tree_query)
    |> join(:inner, [g], assoc(g, :projects))
    |> join(:inner, [_, p], assoc(p, :contributors), as: :contrib)
    |> join(:inner, [contrib: c], assoc(c, :person), as: :person)
    |> select([person: p], p)
    |> distinct([person: p], p.id)
    |> Repo.all()
  end

  def list_goal_access_people(goal_id) when is_binary(goal_id) do
    from(p in Person,
      join: g in assoc(p, :access_group),
      join: b in assoc(g, :bindings),
      join: c in assoc(b, :context),
      where: c.goal_id == ^goal_id and is_nil(p.suspended_at) and b.access_level >= ^Binding.view_access(),
      group_by: p.id,
      select: %{person: p, access_level: max(b.access_level)}
    )
    |> Repo.all()
    |> Enum.map(fn %{person: person, access_level: level} ->
      %{person | access_level: level}
    end)
  end

  @doc """
  Locks the company row until the transaction ends, so parent changes run one at a time
  and cycle checks see a stable hierarchy.
  """
  def lock_hierarchy(%Ecto.Multi{} = multi) do
    Ecto.Multi.run(multi, :hierarchy_lock, fn _, %{me: me} -> {:ok, lock_hierarchy(me.company_id)} end)
  end

  def lock_hierarchy(company_id) do
    Repo.one!(from c in Operately.Companies.Company, where: c.id == ^company_id, select: c.id, lock: "FOR NO KEY UPDATE")
  end

  @doc """
  Allows removing the parent, but rejects a goal itself or any descendant as its parent to prevent cycles.
  """
  def validate_parent_goal(_goal, nil), do: {:ok, nil}

  def validate_parent_goal(goal, parent_goal) do
    root = from(g in Goal, where: g.id == ^parent_goal.id, select: %{id: g.id, parent_goal_id: g.parent_goal_id})
    ancestors = from(g in Goal, join: a in "ancestors", on: g.id == a.parent_goal_id, select: %{id: g.id, parent_goal_id: g.parent_goal_id})

    cycle? =
      from(a in "ancestors", where: a.id == type(^goal.id, :binary_id))
      |> recursive_ctes(true)
      |> with_cte("ancestors", as: ^union(root, ^ancestors))
      |> Repo.exists?()

    if cycle?, do: {:error, :bad_request}, else: {:ok, parent_goal}
  end

  defp goal_contribs_initial_query(goal_id, nil) do
    from(g in Goal, where: g.id == ^goal_id)
  end

  defp goal_contribs_initial_query(goal_id, requester = %Person{}) do
    from(g in Goal, as: :resource, where: g.id == ^goal_id)
    |> Fetch.join_access_level(requester.id)
  end

  def delete_goal_activity_threads(goal_id) do
    from(t in Operately.Comments.CommentThread,
      join: a in Operately.Activities.Activity,
      on: a.comment_thread_id == t.id,
      where: a.action in ^@goal_actions and a.content["goal_id"] == ^goal_id,
      select: t.id
    )
    |> Repo.delete_all()
  end

  alias Operately.Goals.Update

  def list_updates(goal) do
    from(u in Update,
      where: u.goal_id == ^goal.id
    )
    |> Repo.all()
  end

  def create_update(attrs \\ %{}) do
    %Update{}
    |> Update.changeset(attrs)
    |> Operately.Blobs.Attachments.track(nil)
    |> Repo.insert()
  end

  def update_update(%Update{} = update, attrs) do
    update
    |> Update.changeset(attrs)
    |> Operately.Blobs.Attachments.track(nil)
    |> Repo.update()
  end
end
