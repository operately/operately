defmodule OperatelyEmail.Emails.ResourceHubLinkCommentedEmail do
  use Gettext, backend: OperatelyWeb.Gettext
  import OperatelyEmail.Mailers.ActivityMailer

  alias OperatelyEmail.Emails.ResourceHubEmail
  alias OperatelyWeb.Paths
  alias Operately.{Repo, Updates}

  def send(person, activity) do
    with {:ok, link} <- ResourceHubEmail.load_link(activity.content["link_id"]),
         %Updates.Comment{} = comment <- Repo.get(Updates.Comment, activity.content["comment_id"]) do
      %{author: author = %{company: company}} = Repo.preload(activity, author: :company)
      parent = ResourceHubEmail.parent(link)

      company
      |> new()
      |> from(author)
      |> to(person)
      |> subject(gettext("(%{location}) %{author} commented on: %{link_name}", location: parent.name, author: Operately.People.Person.short_name(author), link_name: link.name))
      |> assign(:author, author)
      |> assign(:comment, comment)
      |> assign(:name, link.name)
      |> assign(:cta_url, Paths.link_path(company, link, comment) |> Paths.to_url())
      |> render("resource_hub_link_commented")
    else
      _ -> :skip
    end
  end

  def buffered_item(_person, activity) do
    with {:ok, link} <- ResourceHubEmail.load_link(activity.content["link_id"]),
         %Updates.Comment{} = comment <- Repo.get(Updates.Comment, activity.content["comment_id"]) do
      author = Operately.Repo.preload(activity, :author).author
      company = Operately.Repo.preload(author, :company).company
      parent = ResourceHubEmail.parent(link)
      %{html: excerpt_html, text: excerpt_text} = OperatelyEmail.RichTextExcerpt.excerpt(comment.content)

      %{
        parent_id: parent.id,
        parent_type: parent.type,
        parent_name: parent.name,
        headline: gettext("commented on the link \"%{link_name}\"", link_name: link.name),
        excerpt_html: excerpt_html,
        excerpt_text: excerpt_text,
        item_url: Paths.link_path(company, link, comment) |> Paths.to_url(),
        actor_name: Operately.People.Person.short_name(author),
        occurred_at: activity.inserted_at,
        coalesce_key: nil
      }
    else
      _ -> :skip
    end
  end
end
