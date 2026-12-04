defmodule OperatelyEmail.Emails.CommentAddedEmail do
  use Gettext, backend: OperatelyWeb.Gettext
  import OperatelyEmail.Mailers.ActivityMailer
  alias Operately.Activities.Activity
  alias Operately.Repo
  alias OperatelyWeb.Paths

  def send(person, activity) do
    author = Repo.preload(activity, :author).author
    company = Repo.preload(author, :company).company
    comment = Operately.Updates.get_comment!(activity.content["comment_id"])

    where = get_where(activity)
    parent_activity = Repo.get!(Activity, activity.content["activity_id"])
    link = comment_url(company, parent_activity, comment)

    company
    |> new()
    |> from(author)
    |> to(person)
    |> subject(subject_text(author, where, parent_activity.action))
    |> assign(:author, author)
    |> assign(:comment, comment)
    |> assign(:parent_action, parent_activity.action)
    |> assign(:link, link)
    |> render("comment_added")
  end

  def subject_text(author, location, parent_action) do
    case parent_action do
      "goal_timeframe_editing" ->
        gettext("(%{location}) %{author} commented on the goal timeframe change", location: location, author: Operately.People.Person.short_name(author))

      "goal_closing" ->
        gettext("(%{location}) %{author} commented on the goal closing", location: location, author: Operately.People.Person.short_name(author))

      "goal_reopening" ->
        gettext("(%{location}) %{author} commented on the goal reopening", location: location, author: Operately.People.Person.short_name(author))

      "project_resuming" ->
        gettext("(%{location}) %{author} commented on the project resumption", location: location, author: Operately.People.Person.short_name(author))

      "project_pausing" ->
        gettext("(%{location}) %{author} commented on the project pausing", location: location, author: Operately.People.Person.short_name(author))
    end
  end

  def heading(author, parent_action) do
    case parent_action do
      "goal_timeframe_editing" ->
        gettext("%{author} commented on the goal timeframe change", author: Operately.People.Person.short_name(author))

      "goal_closing" ->
        gettext("%{author} commented on the goal closing", author: Operately.People.Person.short_name(author))

      "goal_reopening" ->
        gettext("%{author} commented on the goal reopening", author: Operately.People.Person.short_name(author))

      "project_resuming" ->
        gettext("%{author} commented on the project resumption", author: Operately.People.Person.short_name(author))

      "project_pausing" ->
        gettext("%{author} commented on the project pausing", author: Operately.People.Person.short_name(author))
    end
  end

  def get_where(activity) do
    cond do
      activity.content["goal_id"] ->
        goal = Operately.Goals.get_goal!(activity.content["goal_id"])
        goal.name

      activity.content["project_id"] ->
        project = Operately.Projects.get_project!(activity.content["project_id"])
        project.name

      true ->
        raise "Unsupported location"
    end
  end

  defp headline("goal_timeframe_editing"), do: gettext("commented on the goal timeframe change")
  defp headline("goal_closing"), do: gettext("commented on the goal closing")
  defp headline("goal_reopening"), do: gettext("commented on the goal reopening")
  defp headline("project_resuming"), do: gettext("commented on the project resumption")
  defp headline("project_pausing"), do: gettext("commented on the project pausing")

  defp comment_url(company, %Activity{action: action} = activity, comment) when action in ~w(project_resuming project_pausing) do
    Paths.project_activity_path(company, activity, comment) |> Paths.to_url()
  end

  defp comment_url(company, %Activity{} = activity, comment) do
    Paths.goal_activity_path(company, activity, comment) |> Paths.to_url()
  end

  def buffered_item(_person, activity) do
    author = Operately.Repo.preload(activity, :author).author
    company = Operately.Repo.preload(author, :company).company
    comment = Operately.Updates.get_comment!(activity.content["comment_id"])
    %{html: excerpt_html, text: excerpt_text} = OperatelyEmail.RichTextExcerpt.excerpt(comment.content)
    {parent_type, parent_id, parent_name} = digest_parent(activity)
    parent_activity = Repo.get!(Activity, activity.content["activity_id"])

    %{
      parent_id: parent_id,
      parent_type: parent_type,
      parent_name: parent_name,
      headline: headline(parent_activity.action),
      excerpt_html: excerpt_html,
      excerpt_text: excerpt_text,
      item_url: comment_url(company, parent_activity, comment),
      actor_name: Operately.People.Person.short_name(author),
      occurred_at: activity.inserted_at,
      coalesce_key: nil
    }
  end

  defp digest_parent(activity) do
    cond do
      activity.content["goal_id"] ->
        goal = Operately.Goals.get_goal!(activity.content["goal_id"])
        {:goal, goal.id, goal.name}

      activity.content["project_id"] ->
        project = Operately.Projects.get_project!(activity.content["project_id"])
        {:project, project.id, project.name}

      activity.content["space_id"] ->
        space = Operately.Groups.get_group!(activity.content["space_id"])
        {:space, space.id, space.name}

      true ->
        raise "Unsupported location"
    end
  end
end
