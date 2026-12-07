defmodule OperatelyEmail.Emails.DiscussionCommentSubmittedEmail do
  use Gettext, backend: OperatelyWeb.Gettext
  import OperatelyEmail.Mailers.ActivityMailer

  alias Operately.Repo
  alias Operately.Updates.Comment
  alias OperatelyWeb.Paths
  alias Operately.Messages.Message

  def send(person, activity) do
    case load_reply(activity) do
      nil -> :skip
      {message, comment} -> send_email(person, activity, message, comment)
    end
  end

  defp send_email(person, activity, message, comment) do
    author = Repo.preload(activity, :author).author
    company = Repo.preload(author, :company).company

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
    case load_reply(activity) do
      nil -> :skip
      {message, comment} -> build_buffered_item(activity, message, comment)
    end
  end

  defp build_buffered_item(activity, message, comment) do
    author = Operately.Repo.preload(activity, :author).author
    company = Operately.Repo.preload(author, :company).company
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

  defp load_reply(activity) do
    with %Message{} = message <- Repo.get(Message, activity.content["discussion_id"]),
         %Comment{} = comment <- Repo.get(Comment, activity.content["comment_id"]) do
      {Repo.preload(message, [:project, :goal]), comment}
    end
  end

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
