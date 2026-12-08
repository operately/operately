defmodule OperatelyEmail.Emails.ResourceHubFileCommentedEmail do
  use Gettext, backend: OperatelyWeb.Gettext
  import OperatelyEmail.Mailers.ActivityMailer

  alias OperatelyEmail.Emails.ResourceHubEmail
  alias OperatelyWeb.Paths
  alias Operately.{Repo, Updates}

  def send(person, activity) do
    with {:ok, file} <- ResourceHubEmail.load_file(activity.content["file_id"]),
         %Updates.Comment{} = comment <- Repo.get(Updates.Comment, activity.content["comment_id"]) do
      %{author: author = %{company: company}} = Repo.preload(activity, author: :company)
      parent = ResourceHubEmail.parent(file)

      company
      |> new()
      |> from(author)
      |> to(person)
      |> subject(gettext("(%{location}) %{author} commented on: %{file_name}", location: parent.name, author: Operately.People.Person.short_name(author), file_name: file.name))
      |> assign(:author, author)
      |> assign(:comment, comment)
      |> assign(:name, file.name)
      |> assign(:cta_url, Paths.file_path(company, file, comment) |> Paths.to_url())
      |> render("resource_hub_file_commented")
    else
      _ -> :skip
    end
  end

  def buffered_item(_person, activity) do
    with {:ok, file} <- ResourceHubEmail.load_file(activity.content["file_id"]),
         %Updates.Comment{} = comment <- Repo.get(Updates.Comment, activity.content["comment_id"]) do
      author = Operately.Repo.preload(activity, :author).author
      company = Operately.Repo.preload(author, :company).company
      parent = ResourceHubEmail.parent(file)
      %{html: excerpt_html, text: excerpt_text} = OperatelyEmail.RichTextExcerpt.excerpt(comment.content)

      %{
        parent_id: parent.id,
        parent_type: parent.type,
        parent_name: parent.name,
        headline: gettext("commented on the file \"%{file_name}\"", file_name: file.name),
        excerpt_html: excerpt_html,
        excerpt_text: excerpt_text,
        item_url: Paths.file_path(company, file, comment) |> Paths.to_url(),
        actor_name: Operately.People.Person.short_name(author),
        occurred_at: activity.inserted_at,
        coalesce_key: nil
      }
    else
      _ -> :skip
    end
  end
end
