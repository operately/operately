defmodule OperatelyEmail.Emails.ResourceHubDocumentEditedEmail do
  use Gettext, backend: OperatelyWeb.Gettext
  import OperatelyEmail.Mailers.ActivityMailer

  alias Operately.Activities.Notifications.MentionedPeople
  alias OperatelyEmail.Emails.ResourceHubEmail
  alias Operately.Repo

  def send(person, activity) do
    with {:ok, document} <- ResourceHubEmail.load_document(activity.content["document_id"]) do
      %{author: author = %{company: company}} = Repo.preload(activity, author: :company)

      parent = ResourceHubEmail.parent(document)
      content = activity.content["content"] || document.content

      company
      |> new()
      |> from(author)
      |> to(person)
      |> subject(subject_text(author, parent, person, document, content))
      |> assign(:author, author)
      |> assign(:document, document)
      |> assign(:content, content)
      |> assign(:cta_url, OperatelyWeb.Paths.document_path(company, document) |> OperatelyWeb.Paths.to_url())
      |> render("resource_hub_document_edited")
    end
  end

  def buffered_item(_person, activity) do
    with {:ok, document} <- ResourceHubEmail.load_document(activity.content["document_id"]) do
      author = Repo.preload(activity, :author).author
      company = Repo.preload(author, :company).company

      parent = ResourceHubEmail.parent(document)
      content = activity.content["content"] || document.content
      %{html: excerpt_html, text: excerpt_text} = OperatelyEmail.RichTextExcerpt.excerpt(content)

      %{
        parent_id: parent.id,
        parent_type: parent.type,
        parent_name: parent.name,
        headline: gettext("updated the document \"%{document_name}\"", document_name: document.name),
        excerpt_html: excerpt_html,
        excerpt_text: excerpt_text,
        item_url: OperatelyWeb.Paths.document_path(company, document) |> OperatelyWeb.Paths.to_url(),
        actor_name: Operately.People.Person.short_name(author),
        occurred_at: activity.inserted_at,
        coalesce_key: nil
      }
    end
  end

  def subject_text(author, parent, person, document, content) do
    if person.id in MentionedPeople.ids(content) do
      gettext("(%{location}) %{author} mentioned you in the document \"%{document_name}\"", location: parent.name, author: Operately.People.Person.short_name(author), document_name: document.name)
    else
      gettext("(%{location}) %{author} updated the document \"%{document_name}\"", location: parent.name, author: Operately.People.Person.short_name(author), document_name: document.name)
    end
  end
end
