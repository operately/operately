defmodule OperatelyEmail.Emails.ProjectDiscussionSubmittedEmail do
  use Gettext, backend: OperatelyWeb.Gettext
  import OperatelyEmail.Mailers.ActivityMailer

  alias Operately.Messages.Message
  alias Operately.Projects.Project
  alias Operately.Repo
  alias OperatelyWeb.Paths

  def send(person, activity) do
    author = Repo.preload(activity, :author).author
    company = Repo.preload(author, :company).company

    {:ok, project} = Project.get(:system, id: activity.content["project_id"])
    discussion = load_discussion!(project, activity)

    title = discussion.title
    message = discussion.body
    link = Paths.project_discussion_path(company, discussion) |> Paths.to_url()

    company
    |> new()
    |> from(author)
    |> to(person)
    |> subject(gettext("(%{location}) %{author} posted: %{title}", location: project.name, author: Operately.People.Person.short_name(author), title: title))
    |> assign(:author, author)
    |> assign(:project, project)
    |> assign(:title, title)
    |> assign(:message, message)
    |> assign(:link, link)
    |> render("project_discussion_submitted")
  end

  def buffered_item(_person, activity) do
    project = Operately.Projects.get_project!(activity.content["project_id"])
    discussion = load_discussion!(project, activity)
    author = Operately.Repo.preload(activity, :author).author
    company = Operately.Repo.preload(author, :company).company
    %{html: excerpt_html, text: excerpt_text} = OperatelyEmail.RichTextExcerpt.excerpt(discussion.body)

    %{
      parent_id: project.id,
      parent_type: :project,
      parent_name: project.name,
      headline: gettext("started the project discussion \"%{discussion_title}\"", discussion_title: discussion.title),
      excerpt_html: excerpt_html,
      excerpt_text: excerpt_text,
      item_url: Paths.project_discussion_path(company, discussion) |> Paths.to_url(),
      actor_name: Operately.People.Person.short_name(author),
      occurred_at: activity.inserted_at,
      coalesce_key: nil
    }
  end

  defp load_discussion!(project, activity) do
    Message.get!(:system, id: activity.content["discussion_id"], project_id: project.id, opts: [getter_profile: :project_discussion])
  end
end
