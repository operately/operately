defmodule OperatelyEmail.Emails.DiscussionPostingEmail do
  use Gettext, backend: OperatelyWeb.Gettext
  import OperatelyEmail.Mailers.ActivityMailer

  alias Operately.Repo
  alias Operately.Messages.Message

  def send(person, activity) do
    case load_message(activity) do
      nil -> :skip
      message -> send_email(person, activity, message)
    end
  end

  defp send_email(person, activity, %Message{space: space, title: title} = message) do
    author = Repo.preload(activity, :author).author
    company = Repo.preload(author, :company).company

    company
    |> new()
    |> from(author)
    |> to(person)
    |> subject(gettext("(%{location}) %{author} posted: %{title}", location: space.name, author: Operately.People.Person.short_name(author), title: title))
    |> assign(:author, author)
    |> assign(:message, message)
    |> assign(:title, title)
    |> assign(:space, space)
    |> assign(:cta_url, OperatelyWeb.Paths.message_path(company, message) |> OperatelyWeb.Paths.to_url())
    |> render("discussion_posting")
  end

  def buffered_item(_person, activity) do
    case load_message(activity) do
      nil -> :skip
      message -> build_buffered_item(activity, message)
    end
  end

  defp build_buffered_item(activity, %Message{space: space, title: title} = message) do
    author = Operately.Repo.preload(activity, :author).author
    company = Operately.Repo.preload(author, :company).company

    %{html: excerpt_html, text: excerpt_text} = OperatelyEmail.RichTextExcerpt.excerpt(message.body)

    %{
      parent_id: space.id,
      parent_type: :space,
      parent_name: space.name,
      headline: gettext("started the discussion \"%{title}\"", title: title),
      excerpt_html: excerpt_html,
      excerpt_text: excerpt_text,
      item_url: OperatelyWeb.Paths.message_path(company, message) |> OperatelyWeb.Paths.to_url(),
      actor_name: Operately.People.Person.short_name(author),
      occurred_at: activity.inserted_at,
      coalesce_key: nil
    }
  end

  defp load_message(activity), do: Repo.get(Message, activity.content["discussion_id"]) |> Repo.preload(:space)
end
