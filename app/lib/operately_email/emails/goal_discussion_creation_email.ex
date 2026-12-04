defmodule OperatelyEmail.Emails.GoalDiscussionCreationEmail do
  use Gettext, backend: OperatelyWeb.Gettext
  import OperatelyEmail.Mailers.ActivityMailer
  alias Operately.{Repo, Goals}
  alias Operately.Messages.Message
  alias OperatelyWeb.Paths

  def send(person, activity) do
    author = Repo.preload(activity, :author).author
    company = Repo.preload(author, :company).company
    goal = Goals.get_goal!(activity.content["goal_id"])

    discussion = Repo.get!(Message, activity.content["discussion_id"])
    title = discussion.title
    message = discussion.body
    link = Paths.goal_discussion_path(company, discussion) |> Paths.to_url()

    company
    |> new()
    |> from(author)
    |> to(person)
    |> subject(gettext("(%{location}) %{author} posted: %{title}", location: goal.name, author: Operately.People.Person.short_name(author), title: title))
    |> assign(:author, author)
    |> assign(:goal, goal)
    |> assign(:title, title)
    |> assign(:message, message)
    |> assign(:link, link)
    |> render("goal_discussion_creation")
  end

  def buffered_item(_person, activity) do
    goal = Operately.Goals.get_goal!(activity.content["goal_id"])
    discussion = Repo.get!(Message, activity.content["discussion_id"])
    author = Repo.preload(activity, :author).author
    company = Repo.preload(author, :company).company
    %{html: excerpt_html, text: excerpt_text} = OperatelyEmail.RichTextExcerpt.excerpt(discussion.body)

    %{
      parent_id: goal.id,
      parent_type: :goal,
      parent_name: goal.name,
      headline: gettext("started a goal discussion: %{discussion_title}", discussion_title: discussion.title),
      excerpt_html: excerpt_html,
      excerpt_text: excerpt_text,
      item_url: Paths.goal_discussion_path(company, discussion) |> Paths.to_url(),
      actor_name: Operately.People.Person.short_name(author),
      occurred_at: activity.inserted_at,
      coalesce_key: nil
    }
  end
end
