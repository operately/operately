defmodule Operately.Projects do
  import Ecto.Query, warn: false

  alias Operately.Repo
  alias Ecto.Multi

  alias Operately.People.Person
  alias Operately.Activities
  alias Operately.Access.Fetch
  alias Operately.Messages.Message
  alias Operately.Repo.Locking
  alias Operately.Search.IndexUpdates
  alias Operately.Search.CoreWorkIndexUpdates
  alias Operately.Updates.{Comment, Reaction}

  alias Operately.Projects.{
    Project,
    PhaseHistory,
    Contributor,
    Milestone,
    CheckIn
  }

  def get_project(id), do: Repo.get(Project, id)

  def get_project!(id), do: Repo.get!(Project, id)

  def get_project_with_access_level(project_id, person_id) do
    from(p in Project, as: :resource, where: p.id == ^project_id)
    |> Fetch.get_resource_with_access_level(person_id)
  end

  def get_check_in!(id) do
    Repo.get!(CheckIn, id)
  end

  def get_check_ins!(project_id) do
    from(c in CheckIn, where: c.project_id == ^project_id)
    |> Repo.all()
    |> Operately.Drafts.sort_by_display_date_desc()
  end

  def get_check_in_with_access_level(check_in_id, person_id) do
    from(c in CheckIn, as: :resource, where: c.id == ^check_in_id)
    |> Fetch.get_resource_with_access_level(person_id)
  end

  def list_check_ins(project_id) do
    from(c in CheckIn, where: c.project_id == ^project_id)
    |> Repo.all()
  end

  def update_check_in(%CheckIn{} = check_in, attrs) do
    check_in
    |> CheckIn.changeset(attrs)
    |> Operately.Blobs.Attachments.track(nil)
    |> Repo.update()
  end

  defdelegate create_project(params), to: Operately.Operations.ProjectCreation, as: :run
  defdelegate list_projects(person, filters), to: Operately.Projects.ListOperation, as: :run

  def update_project(%Project{} = project, attrs) do
    board_attrs = Map.take(attrs, [:task_statuses, :tasks_kanban_state])

    if map_size(board_attrs) == 0 do
      project |> Project.changeset(attrs) |> Operately.Blobs.Attachments.track(nil) |> Repo.update()
    else
      update_project_and_board(project, Map.drop(attrs, Map.keys(board_attrs)), board_attrs)
    end
  end

  defp update_project_and_board(project, attrs, board_attrs) do
    alias Operately.Tasks.TaskBoard

    Multi.new()
    |> Multi.run(:board, fn _, _ ->
      with {:ok, board} <- TaskBoard.for_project(project) do
        Operately.Tasks.BoardSync.lock_board(board.id)
      end
    end)
    |> Multi.update(:updated_board, fn %{board: board} -> TaskBoard.changeset(board, board_attrs) end)
    |> Multi.update(:project, Project.changeset(project, attrs) |> Operately.Blobs.Attachments.track(nil))
    |> Multi.run(:result, fn _, %{project: project, updated_board: board} -> {:ok, %{project | task_board: board}} end)
    |> Repo.transaction()
    |> Repo.extract_result(:result)
  end

  def rename_project(author, project, new_name) do
    Multi.new()
    |> Multi.update(:project, change_project(project, %{name: new_name}))
    |> Activities.insert_sync(author.id, :project_renamed, fn changes -> %{
      company_id: project.company_id,
      space_id: project.group_id,
      project_id: project.id,
      old_name: project.name,
      new_name: changes.project.name
    } end)
    |> IndexUpdates.enqueue(:search_project, "project", fn changes -> changes.project.id end)
    |> CoreWorkIndexUpdates.enqueue_project(fn changes -> changes.project.id end)
    |> Repo.transaction()
    |> OperatelyWeb.Api.Subscriptions.ProjectUpdated.broadcast_result(project.id)
    |> extract_rename_result()
  end

  defp extract_rename_result({:ok, %{project: project}}), do: {:ok, project}
  defp extract_rename_result({:error, :project, %Ecto.Changeset{errors: [name: error]}, _changes}), do: {:error, {:invalid_name, error}}
  defp extract_rename_result({:error, step, reason, _changes}), do: {:error, {step, reason}}

  def change_project(%Project{} = project, attrs \\ %{}) do
    Project.changeset(project, attrs)
  end

  def delete_project(%Project{} = project) do
    Multi.new()
    # Message inserts lock the project through the foreign key. Replies and reactions lock the message.
    |> Multi.run(:locked_project, fn repo, _ -> Locking.lock_for_update(repo, project) end)
    |> Multi.run(:discussion_ids, fn repo, _ ->
      query = from(m in Message, where: m.project_id == ^project.id, order_by: m.id, select: m.id, lock: "FOR UPDATE")
      {:ok, repo.all(query)}
    end)
    |> Multi.delete_all(:discussion_replies, fn %{discussion_ids: ids} ->
      from(c in Comment, where: c.entity_type == :message and c.entity_id in ^ids)
    end)
    |> Multi.delete_all(:discussion_reactions, fn %{discussion_ids: ids} ->
      from(r in Reaction, where: r.entity_type == :message and r.entity_id in ^ids)
    end)
    |> IndexUpdates.delete_scope(:search_project_scope, :project_id, project.id)
    |> Multi.delete(:project, fn %{locked_project: locked_project} -> locked_project end)
    |> Repo.transaction()
    |> case do
      {:error, :locked_project, :not_found, _} -> {:error, :not_found}
      result -> Repo.extract_result(result, :project)
    end
  end

  def get_milestones(ids) do
    Repo.all(from m in Milestone, where: m.id in ^ids)
  end

  def get_milestone!(id, opts \\ []), do: Repo.get!(Milestone, id, opts)

  def get_milestone_by_name(project, milestone_name) do
    Repo.one(from m in Milestone,
      where: m.project_id == ^project.id,
      where: m.title == ^milestone_name)
  end

  def get_milestone_with_access_level(milestone_id, person_id) do
    from(m in Milestone, as: :resource, where: m.id == ^milestone_id)
    |> Fetch.get_resource_with_access_level(person_id)
  end

  def list_project_milestones(project) do
    query = from m in Milestone,
      where: m.project_id == ^project.id,
      order_by: [asc: m.id]

    Repo.all(query)
  end

  def create_milestone(attrs) do
    Milestone.changeset(attrs)
    |> Operately.Blobs.Attachments.track(nil)
    |> Repo.insert()
  end

  def update_milestone(%Milestone{} = milestone, attrs) do
    milestone
    |> Milestone.changeset(attrs)
    |> Operately.Blobs.Attachments.track(nil)
    |> Repo.update()
  end

  def change_milestone(%Milestone{} = milestone, attrs \\ %{}) do
    Milestone.changeset(milestone, attrs)
  end

  def get_contributor!(person_id: person_id, project_id: project_id) do
    Repo.one(from c in Contributor, where: c.person_id == ^person_id and c.project_id == ^project_id)
  end

  def get_contributor!(id) do
    Repo.get!(Contributor, id)
  end

  def get_contributor_role!(project, person_id) do
    Repo.one(from c in Contributor,
      where: c.project_id == ^project.id,
      where: c.person_id == ^person_id,
      select: c.role,
      limit: 1)
  end

  def get_person_by_role(project, role) do
    query = from p in Person,
      inner_join: c in Contributor, on: c.person_id == p.id,
      where: c.project_id == ^project.id,
      where: c.role == ^role,
      limit: 1

    Repo.one(query)
  end

  def get_champion(project) do
    get_person_by_role(project, :champion)
  end

  def get_reviewer(project) do
    get_person_by_role(project, :reviewer)
  end

  def list_project_contributors(project) do
    query = (from c in Contributor, where: c.project_id == ^project.id, preload: :person)

    query
    |> Contributor.order_by_role_and_insertion_at()
    |> Repo.all()
  end

  def list_project_contributor_candidates(company_id, project_id, query, exclude_ids, limit) do
    ilike_pattern = "%#{query}%"

    query = (
      from person in Person,
      left_join: contrib in Contributor, on: contrib.project_id == ^project_id and contrib.person_id == person.id,
      where: is_nil(contrib.project_id),
      where: person.id not in ^exclude_ids,
      where: ilike(person.full_name, ^ilike_pattern) or ilike(person.title, ^ilike_pattern),
      where: not person.suspended and person.company_id == ^company_id,
      limit: ^limit
    )

    Repo.all(query)
  end

  defdelegate create_contributor(author, attrs), to: Operately.Operations.ProjectContributorAddition, as: :run

  def update_contributor(%Contributor{} = contributor, attrs) do
    contributor
    |> Contributor.changeset(attrs)
    |> Repo.update()
  end

  def delete_contributor(%Contributor{} = contributor) do
    Repo.delete(contributor)
  end

  def change_contributor(%Contributor{} = contributor, attrs \\ %{}) do
    Contributor.changeset(contributor, attrs)
  end

  def get_pitch(project) do
    Repo.preload(project, :pitch).pitch
  end

  def get_plan(project) do
    Repo.preload(project, :plan).plan
  end

  def get_execution_review(project) do
    Repo.preload(project, :execution_review).execution_review
  end

  def get_control_review(project) do
    Repo.preload(project, :control_review).control_review
  end

  # Phase History

  def list_project_phase_history(project) do
    Operately.Repo.preload(project, :phase_history).phase_history
  end

  def get_phase_history!(id), do: Repo.get!(PhaseHistory, id)

  def create_phase_history(attrs \\ %{}) do
    %PhaseHistory{}
    |> PhaseHistory.changeset(attrs)
    |> Repo.insert()
  end

  def update_phase_history(%PhaseHistory{} = phase_history, attrs) do
    phase_history
    |> PhaseHistory.changeset(attrs)
    |> Repo.update()
  end

  def delete_phase_history(%PhaseHistory{} = phase_history) do
    Repo.delete(phase_history)
  end

  def change_phase_history(%PhaseHistory{} = phase_history, attrs \\ %{}) do
    PhaseHistory.changeset(phase_history, attrs)
  end

  def find_first_phase_history(project_id) do
    Repo.one(from ph in PhaseHistory,
      where: ph.project_id == ^project_id,
      where: ph.phase == ^:planning,
      order_by: [asc: ph.start_time],
      limit: 1)
  end

  def record_phase_history(project, old_phase, new_phase) do
    Repo.transaction(fn ->
      previous_phase_history = Repo.one(from ph in PhaseHistory,
        where: ph.project_id == ^project.id,
        where: ph.phase == ^old_phase,
        where: is_nil(ph.end_time),
        limit: 1)

      if previous_phase_history do
        previous_phase_history
        |> PhaseHistory.changeset(%{end_time: DateTime.utc_now()})
        |> Repo.update()
      end

      {:ok, phase} = create_phase_history(%{
        project_id: project.id,
        phase: new_phase,
        start_time: DateTime.utc_now()
      })

      phase
    end)
  end

  def outdated?(project) do
    if project.next_check_in_scheduled_at do
      today = Date.utc_today()
      check_in_day = DateTime.to_date(project.next_check_in_scheduled_at)
      check_in_missed_by = Date.diff(today, check_in_day)

      cond do
        project.status == "closed" -> false
        project.status == "paused" -> false
        not project_started?(project) -> false
        check_in_missed_by > 3 -> true
        true -> false
      end
    else
      true
    end
  end

  defp project_started?(project) do
    case project.timeframe do
      nil -> true
      %{contextual_start_date: nil} -> true
      %{contextual_start_date: %{date: start_date}} -> Date.compare(start_date, Date.utc_today()) != :gt
      _ -> true
    end
  end


  alias Operately.Projects.Retrospective

  def get_retrospective!(id), do: Repo.get!(Retrospective, id)

  def create_retrospective(attrs) do
    %Retrospective{}
    |> Retrospective.changeset(attrs)
    |> Operately.Blobs.Attachments.track(nil)
    |> Repo.insert()
  end

  def update_retrospective(%Retrospective{} = retrospective, attrs) do
    retrospective
    |> Retrospective.changeset(attrs)
    |> Operately.Blobs.Attachments.track(nil)
    |> Repo.update()
  end
end
