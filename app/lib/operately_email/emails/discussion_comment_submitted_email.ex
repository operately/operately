defmodule OperatelyEmail.Emails.DiscussionCommentSubmittedEmail do
  use Gettext, backend: OperatelyWeb.Gettext
  import OperatelyEmail.Mailers.ActivityMailer

  alias Operately.Repo
  alias Operately.Updates
  alias OperatelyWeb.Paths
  alias Operately.Messages.Message

  def send(person, activity) do
    author = Repo.preload(activity, :author).author
    company = Repo.preload(author, :company).company

    message = load_message!(activity)
    comment = Updates.get_comment!(activity.content["comment_id"])
    {_, parent} = parent(message, activity)

    company
    |> new()
    |> from(author)
    |> to(person)
    |> subject(gettext("(%{location}) %{author} commented on: %{title}", location: parent.name, author: Operately.People.Person.short_name(author), title: message.title))
    |> assign(:author, author)
    |> assign(:title, message.title)
    |> assign(:comment, comment)
    |> assign(:cta_url, comment_url(company, message, comment))
    |> render("discussion_comment_submitted")
  end

  def buffered_item(_person, activity) do
    author = Operately.Repo.preload(activity, :author).author
    company = Operately.Repo.preload(author, :company).company
    message = load_message!(activity)
    comment = Updates.get_comment!(activity.content["comment_id"])
    {parent_type, parent} = parent(message, activity)
    %{html: excerpt_html, text: excerpt_text} = OperatelyEmail.RichTextExcerpt.excerpt(comment.content)

    %{
      parent_id: parent.id,
      parent_type: parent_type,
      parent_name: parent.name,
      headline: gettext("commented on the discussion \"%{title}\"", title: message.title),
      excerpt_html: excerpt_html,
      excerpt_text: excerpt_text,
      item_url: comment_url(company, message, comment),
      actor_name: Operately.People.Person.short_name(author),
      occurred_at: activity.inserted_at,
      coalesce_key: nil
    }
  end

  defp load_message!(activity), do: Message.get!(:system, id: activity.content["discussion_id"], opts: [preload: [:project, :goal]])

  defp parent(%Message{goal: %Operately.Goals.Goal{} = goal}, _activity), do: {:goal, goal}
  defp parent(%Message{project: %Operately.Projects.Project{} = project}, _activity), do: {:project, project}
  defp parent(_message, activity), do: {:space, Operately.Groups.get_group!(activity.content["space_id"])}

  defp comment_url(company, %Message{goal_id: id} = message, comment) when not is_nil(id) do
    Paths.goal_discussion_path(company, message, comment) |> Paths.to_url()
  end

  defp comment_url(company, %Message{project_id: nil} = message, comment) do
    Paths.message_path(company, message, comment) |> Paths.to_url()
  end

  defp comment_url(company, message, comment) do
    Paths.project_discussion_path(company, message, comment) |> Paths.to_url()
  end
end
