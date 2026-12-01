defmodule OperatelyEmail.Emails.CommentAddedEmail do
  use Gettext, backend: OperatelyWeb.Gettext
  import OperatelyEmail.Mailers.ActivityMailer
  alias Operately.Activities.Activity
  alias Operately.Messages.Message
  alias Operately.Repo
  alias OperatelyWeb.Paths

  def send(person, activity) do
    author = Repo.preload(activity, :author).author
    company = Repo.preload(author, :company).company
    comment = Operately.Updates.get_comment!(activity.content["comment_id"])

    where = get_where(activity)
    target = load_target!(activity)
    context = comment_context(target)
    link = comment_url(company, target, comment)

    company
    |> new()
    |> from(author)
    |> to(person)
    |> subject(subject_text(author, where, context))
    |> assign(:author, author)
    |> assign(:comment, comment)
    |> assign(:comment_context, context)
    |> assign(:link, link)
    |> render("comment_added")
  end

  defp load_target!(activity) do
    parent_activity = Repo.get!(Activity, activity.content["activity_id"])

    case parent_activity do
      %Activity{action: "goal_discussion_creation", content: %{"discussion_id" => id, "goal_id" => goal_id}} ->
        Message.get!(:system, id: id, goal_id: goal_id, opts: [getter_profile: :goal_discussion])

      %Activity{action: "project_discussion_submitted", content: %{"discussion_id" => id, "project_id" => project_id}} ->
        Message.get!(:system, id: id, project_id: project_id, opts: [getter_profile: :project_discussion])

      _ ->
        Repo.preload(parent_activity, :comment_thread)
    end
  end

  defp comment_context(%Message{title: title}), do: {:discussion, title}

  defp comment_context(%Activity{action: action}) when action in ~w(goal_timeframe_editing goal_closing goal_reopening project_resuming project_pausing) do
    {String.to_existing_atom(action), nil}
  end

  def subject_text(author, location, context) do
    case context do
      {:goal_timeframe_editing, _} ->
        gettext("(%{location}) %{author} commented on the goal timeframe change", location: location, author: Operately.People.Person.short_name(author))

      {:goal_closing, _} ->
        gettext("(%{location}) %{author} commented on the goal closing", location: location, author: Operately.People.Person.short_name(author))

      {:goal_reopening, _} ->
        gettext("(%{location}) %{author} commented on the goal reopening", location: location, author: Operately.People.Person.short_name(author))

      {:project_resuming, _} ->
        gettext("(%{location}) %{author} commented on the project resumption", location: location, author: Operately.People.Person.short_name(author))

      {:project_pausing, _} ->
        gettext("(%{location}) %{author} commented on the project pausing", location: location, author: Operately.People.Person.short_name(author))

      {:discussion, title} ->
        gettext("(%{location}) %{author} commented on: %{title}", location: location, author: Operately.People.Person.short_name(author), title: title)
    end
  end

  def heading(author, context) do
    case context do
      {:goal_timeframe_editing, _} ->
        gettext("%{author} commented on the goal timeframe change", author: Operately.People.Person.short_name(author))

      {:goal_closing, _} ->
        gettext("%{author} commented on the goal closing", author: Operately.People.Person.short_name(author))

      {:goal_reopening, _} ->
        gettext("%{author} commented on the goal reopening", author: Operately.People.Person.short_name(author))

      {:project_resuming, _} ->
        gettext("%{author} commented on the project resumption", author: Operately.People.Person.short_name(author))

      {:project_pausing, _} ->
        gettext("%{author} commented on the project pausing", author: Operately.People.Person.short_name(author))

      {:discussion, title} ->
        gettext("%{author} commented on: %{title}", author: Operately.People.Person.short_name(author), title: title)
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

  defp headline({:discussion, title}), do: gettext("commented on: %{title}", title: title)
  defp headline({:goal_timeframe_editing, _}), do: gettext("commented on the goal timeframe change")
  defp headline({:goal_closing, _}), do: gettext("commented on the goal closing")
  defp headline({:goal_reopening, _}), do: gettext("commented on the goal reopening")
  defp headline({:project_resuming, _}), do: gettext("commented on the project resumption")
  defp headline({:project_pausing, _}), do: gettext("commented on the project pausing")

  defp comment_url(company, %Message{goal_id: id} = discussion, comment) when not is_nil(id) do
    Paths.goal_discussion_path(company, discussion, comment) |> Paths.to_url()
  end

  defp comment_url(company, %Message{} = discussion, comment) do
    Paths.project_discussion_path(company, discussion, comment) |> Paths.to_url()
  end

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
    target = load_target!(activity)

    %{
      parent_id: parent_id,
      parent_type: parent_type,
      parent_name: parent_name,
      headline: target |> comment_context() |> headline(),
      excerpt_html: excerpt_html,
      excerpt_text: excerpt_text,
      item_url: comment_url(company, target, comment),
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
