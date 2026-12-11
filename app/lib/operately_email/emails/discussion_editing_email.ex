defmodule OperatelyEmail.Emails.DiscussionEditingEmail do
  use Gettext, backend: OperatelyWeb.Gettext
  import OperatelyEmail.Mailers.ActivityMailer

  alias Operately.Activities.Notifications.MentionedPeople
  alias Operately.Messages.Message
  alias Operately.People.Person
  alias Operately.Repo
  alias OperatelyWeb.Paths

  def send(person, activity) do
    with {:ok, edit} <- load_edit(person, activity) do
      edit.company
      |> new()
      |> from(edit.author)
      |> to(person)
      |> subject(subject_text(person, edit))
      |> assign(:author, edit.author)
      |> assign(:title, edit.title)
      |> assign(:body, edit.body)
      |> assign(:cta_url, edit.url)
      |> render("discussion_editing")
    end
  end

  def buffered_item(person, activity) do
    with {:ok, edit} <- load_edit(person, activity) do
      %{html: excerpt_html, text: excerpt_text} = OperatelyEmail.RichTextExcerpt.excerpt(edit.body)

      %{
        parent_id: edit.parent.id,
        parent_type: edit.parent_type,
        parent_name: edit.parent.name,
        headline: gettext("edited the discussion \"%{title}\"", title: edit.title),
        excerpt_html: excerpt_html,
        excerpt_text: excerpt_text,
        item_url: edit.url,
        actor_name: Person.short_name(edit.author),
        occurred_at: activity.inserted_at,
        coalesce_key: nil
      }
    end
  end

  defp load_edit(person, %{content: %{"discussion_id" => id}} = activity) when is_binary(id) do
    with {:ok, %{state: :published} = message} <- Message.get(person, id: id, opts: [preload: [:space, :project, :goal]]),
         %{author: %{company: %Operately.Companies.Company{} = company} = author} <- Repo.preload(activity, author: :company) do
      {parent_type, parent, path} = location(company, message)

      {:ok, %{
        company: company,
        author: author,
        parent_type: parent_type,
        parent: parent,
        title: activity.content["title"] || message.title,
        body: activity.content["body"] || message.body,
        url: Paths.to_url(path)
      }}
    else
      _ -> :skip
    end
  end

  defp load_edit(_person, _activity), do: :skip

  defp location(company, %{project: %Operately.Projects.Project{} = project} = message),
    do: {:project, project, Paths.project_discussion_path(company, message)}

  defp location(company, %{goal: %Operately.Goals.Goal{} = goal} = message),
    do: {:goal, goal, Paths.goal_discussion_path(company, message)}

  defp location(company, %{space: space} = message), do: {:space, space, Paths.message_path(company, message)}

  defp subject_text(person, edit) do
    if person.id in MentionedPeople.ids(edit.body) do
      gettext("(%{location}) %{author} mentioned you in the discussion \"%{title}\"", location: edit.parent.name, author: Person.short_name(edit.author), title: edit.title)
    else
      gettext("(%{location}) %{author} edited the discussion \"%{title}\"", location: edit.parent.name, author: Person.short_name(edit.author), title: edit.title)
    end
  end
end
