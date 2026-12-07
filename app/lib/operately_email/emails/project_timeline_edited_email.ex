defmodule OperatelyEmail.Emails.ProjectTimelineEditedEmail do
  use Gettext, backend: OperatelyWeb.Gettext
  import OperatelyEmail.Mailers.ActivityMailer
  alias Operately.{Repo, Projects}
  alias Operately.Projects.Milestone

  def send(person, activity) do
    author = Repo.preload(activity, :author).author
    company = Repo.preload(author, :company).company
    project = Projects.get_project!(activity.content["project_id"])

    content = activity.content

    old_duration = calculate_duration(content["old_start_date"], content["old_end_date"])
    new_duration = calculate_duration(content["new_start_date"], content["new_end_date"])
    duration_changed = old_duration != new_duration

    new_milestones = load_new_milestones(content["new_milestones"])

    link = OperatelyWeb.Paths.project_path(company, project) |> OperatelyWeb.Paths.to_url()

    company
    |> new()
    |> from(author)
    |> to(person)
    |> subject(gettext("(%{project_name}) %{author} edited the timeline", project_name: project.name, author: Operately.People.Person.short_name(author)))
    |> assign(:author, author)
    |> assign(:project, project)
    |> assign(:activity, activity)
    |> assign(:duration_changed, duration_changed)
    |> assign(:old_duration, old_duration)
    |> assign(:new_duration, new_duration)
    |> assign(:new_milestones, new_milestones)
    |> assign(:link, link)
    |> render("project_timeline_edited")
  end

  defp load_new_milestones([]), do: []

  defp load_new_milestones(entries) do
    ids = Enum.map(entries, & &1["milestone_id"])
    milestones_by_id = Projects.get_milestones(ids) |> Map.new(&{&1.id, &1})

    Enum.map(ids, fn id ->
      case Map.fetch(milestones_by_id, id) do
        {:ok, milestone} -> milestone
        :error -> raise Ecto.NoResultsError, queryable: Milestone
      end
    end)
  end

  defp calculate_duration(start_time, end_time) do
    if start_time && end_time do
      duration_in_days = Date.diff(parse_date(end_time), parse_date(start_time))
      duration_in_weeks = div(duration_in_days, 7)

      cond do
        duration_in_days == 0 -> gettext("0 days")
        duration_in_days < 7 -> ngettext("1 day", "%{count} days", duration_in_days)
        true -> ngettext("1 week", "%{count} weeks", duration_in_weeks)
      end
    else
      :undefined
    end
  end

  defp parse_date(%Date{} = date), do: date
  defp parse_date(date) when is_binary(date), do: Date.from_iso8601!(date)

  def buffered_item(_person, activity) do
    project = Operately.Projects.get_project!(activity.content["project_id"])
    author = Operately.Repo.preload(activity, :author).author
    company = Operately.Repo.preload(author, :company).company
    start_date = activity.content["new_start_date"]
    end_date = activity.content["new_end_date"]

    %{
      parent_id: project.id,
      parent_type: :project,
      parent_name: project.name,
      headline: buffered_headline(start_date, end_date),
      excerpt_html: nil,
      excerpt_text: nil,
      item_url: OperatelyWeb.Paths.project_path(company, project) |> OperatelyWeb.Paths.to_url(),
      actor_name: Operately.People.Person.short_name(author),
      occurred_at: activity.inserted_at,
      coalesce_key: nil
    }
  end

  defp buffered_headline(nil, nil), do: gettext("updated the project's timeline")
  defp buffered_headline(start_date, nil), do: gettext("updated the project's timeline to start on %{start_date}", start_date: OperatelyEmail.DateFormatting.format(start_date))
  defp buffered_headline(nil, end_date), do: gettext("updated the project's timeline to end on %{end_date}", end_date: OperatelyEmail.DateFormatting.format(end_date))
  defp buffered_headline(start_date, end_date), do: gettext("updated the project's timeline from %{start_date} to %{end_date}", start_date: OperatelyEmail.DateFormatting.format(start_date), end_date: OperatelyEmail.DateFormatting.format(end_date))


end
