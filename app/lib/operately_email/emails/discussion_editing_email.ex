defmodule OperatelyEmail.Emails.DiscussionEditingEmail do
  use Gettext, backend: OperatelyWeb.Gettext
  alias Operately.Messages.Message
  alias Operately.Repo

  def send(_person, _activity) do
    raise "Email for DiscussionEditing not implemented"
  end

  def buffered_item(_person, activity) do
    activity = Repo.preload(activity, author: :company)

    {:ok, message} =
      Message.get(:system, id: activity.content["discussion_id"], opts: [preload: :space])

    buffered_item(nil, activity, message)
  end

  def buffered_item(_person, activity, %{space: space, title: title} = message) do
    author = activity.author
    company = author.company
    %{html: excerpt_html, text: excerpt_text} = OperatelyEmail.RichTextExcerpt.excerpt(message.body)

    %{
      parent_id: space.id,
      parent_type: :space,
      parent_name: space.name,
      headline: gettext("edited the discussion \"%{title}\"", title: title),
      excerpt_html: excerpt_html,
      excerpt_text: excerpt_text,
      item_url: OperatelyWeb.Paths.message_path(company, message) |> OperatelyWeb.Paths.to_url(),
      actor_name: Operately.People.Person.short_name(author),
      occurred_at: activity.inserted_at,
      coalesce_key: nil
    }
  end
end
