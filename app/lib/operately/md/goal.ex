defmodule Operately.MD.Goal do
  use Gettext, backend: OperatelyWeb.Gettext
  import Ecto.Query, only: [from: 2]
  alias Operately.{Drafts, Goals}

  def render(goal, viewer \\ nil) do
    targets = if viewer, do: Goals.targets_with_current_values(viewer), else: from(t in Goals.Target, where: is_nil(t.baseline_period))
    goal = Operately.Repo.preload(goal, updates: [:author], targets: targets, checks: [], group: [], parent_goal: [], projects: [], champion: [], reviewer: [])
    updates = published_updates(goal.updates)
    updates = if viewer, do: Operately.Goals.CheckInTargets.load_visibility(updates, viewer), else: updates

    discussions =
      Operately.Messages.Message.for_goal(goal.id)
      |> Operately.Repo.all()
      |> Operately.Repo.preload([:author, reactions: :person, comments: [:author, reactions: :person]])

    """
    # #{goal.name}

    #{render_overview_info(goal)}
    #{render_description(goal)}
    #{render_people(goal)}
    #{Operately.MD.Goal.Timeframe.render(goal)}
    #{render_targets(goal.targets)}
    #{Operately.MD.Goal.Checklist.render(goal)}
    #{render_projects(goal.projects)}
    #{Operately.MD.Goal.CheckIns.render(updates)}
    #{Operately.MD.Goal.Discussions.render(discussions)}
    #{render_retrospective(goal.retrospective)}
    """
    |> compact_empty_lines()
  end

  defp render_overview_info(goal) do
    """
    #{gettext("Status")}: #{Operately.Goals.Goal.status(goal)}
    #{gettext("Progress")}: #{Operately.Goals.Goal.progress_percentage(goal)}%
    #{gettext("Space")}: #{goal.group.name}
    #{gettext("Created")}: #{render_date(goal.inserted_at)}
    #{gettext("Last Updated")}: #{render_date(goal.updated_at)}
    """
    |> then(fn info ->
      if goal.closed_at do
        info <> "#{gettext("Closed At")}: #{render_date(goal.closed_at)}"
      else
        info
      end
    end)
    |> then(fn info ->
      if goal.deleted_at do
        info <> "#{gettext("Archived At")}: #{render_date(goal.deleted_at)}"
      else
        info
      end
    end)
    |> then(fn info ->
      if goal.parent_goal do
        info <> "#{gettext("Parent Goal")}: #{goal.parent_goal.name}"
      else
        info <> "#{gettext("Parent Goal: None (Top Level Goal)")}"
      end
    end)
    |> then(fn info -> info <> "\n\n" end)
  end

  defp render_description(goal) do
    if goal.description do
      """
      ## #{gettext("Description")}

      #{Operately.MD.RichText.render(goal.description)}
      """
    else
      """
      ## #{gettext("Description")}

      _#{gettext("No description provided.")}_
      """
    end
  end

  defp render_date(d) do
    Operately.Time.as_date(d) |> Date.to_iso8601()
  end

  defp render_targets([]) do
    """
    ## #{gettext("Targets")}

    _#{gettext("No targets defined.")}_
    """
  end

  defp render_targets(targets) do
    """
    ## #{gettext("Targets")}

    #{targets |> Enum.sort_by(& &1.index) |> Enum.map_join("\n", fn target ->
      progress = calculate_target_progress(target)
      current_value = if is_nil(target.value), do: gettext("Unavailable"), else: "#{target.value} #{target.unit}"

      """
      #{target.index + 1}. #{target.name}
        - #{gettext("Current Value")}: #{current_value}
        - #{gettext("Target")}: #{target.to} #{target.unit}
        - #{gettext("Starting From")}: #{target.from} #{target.unit}
        - #{gettext("Progress")}: #{progress}%
      """
    end)}
    """
  end

  defp calculate_target_progress(%{value: value, from: from, to: to}) when is_number(value) and from != to do
    progress = (value - from) / (to - from) * 100
    Float.round(progress, 1)
  end

  defp calculate_target_progress(_), do: 0.0

  defp render_retrospective(retrospective) do
    if retrospective do
      """
      ## #{gettext("Retrospective")}

      #{Operately.MD.RichText.render(retrospective.content)}
      """
    else
      ""
    end
  end

  defp render_people(goal) do
    """
    ## #{gettext("People Involved")}

    """
    |> then(fn msg ->
      if goal.champion do
        msg <> "\n" <> "#{gettext("Champion")}: #{goal.champion.full_name} (#{goal.champion.title})"
      else
        msg <> "\n" <> "#{gettext("Champion: Not Assigned")}"
      end
    end)
    |> then(fn msg ->
      if goal.reviewer do
        msg <> "\n" <> "#{gettext("Reviewer")}: #{goal.reviewer.full_name} (#{goal.reviewer.title})"
      else
        msg <> "\n" <> "#{gettext("Reviewer: Not Assigned")}"
      end
    end)
    |> then(fn msg -> msg <> "\n" end)
  end

  defp render_projects([]), do: ""

  defp render_projects(projects) when is_list(projects) do
    """
    ## #{gettext("Related Projects")}

    #{Enum.map_join(projects, "\n", fn project -> "- #{project.name} (ID: #{project.id})" end)}
    """
  end

  defp compact_empty_lines(text) do
    text |> String.replace(~r/\n{3,}/, "\n\n")
  end

  defp published_updates(updates) when is_list(updates) do
    updates
    |> Enum.filter(&(&1.state == :published))
    |> Drafts.sort_by_display_date_desc()
  end
end
