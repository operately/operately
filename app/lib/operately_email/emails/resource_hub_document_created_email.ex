defmodule OperatelyEmail.Emails.ResourceHubDocumentCreatedEmail do
  use Gettext, backend: OperatelyWeb.Gettext
  import OperatelyEmail.Mailers.ActivityMailer

  alias OperatelyEmail.Emails.ResourceHubEmail
  alias Operately.Repo
  alias Operately.ResourceHubs.Document

  def send(person, activity) do
    with {:ok, document} <- ResourceHubEmail.load_document(activity.content["document_id"]) do
      author = Repo.preload(activity, :author).author
      company = Repo.preload(author, :company).company

      parent = ResourceHubEmail.parent(document)

      copied_document = get_copied_document(activity.content["copied_document_id"])

      company
      |> new()
      |> from(author)
      |> to(person)
      |> subject(subject_text(author, parent, document, activity.content["copied_document_id"]))
      |> assign(:author, author)
      |> assign(:document, document)
      |> assign(:copied_document, copied_document)
      |> assign(:cta_url, OperatelyWeb.Paths.document_path(company, document) |> OperatelyWeb.Paths.to_url())
      |> render("resource_hub_document_created")
    end
  end

  def subject_text(author, parent, document, copied_document_id) do
    if copied_document_id do
      gettext("(%{location}) %{author} copied a document: %{document_name}", location: parent.name, author: Operately.People.Person.short_name(author), document_name: document.name)
    else
      gettext("(%{location}) %{author} added a document: %{document_name}", location: parent.name, author: Operately.People.Person.short_name(author), document_name: document.name)
    end
  end


  defp get_copied_document(nil), do: nil
  defp get_copied_document(id), do: Repo.get(Document, id)

  def buffered_item(_person, activity) do
    with {:ok, document} <- ResourceHubEmail.load_document(activity.content["document_id"]) do
      author = Operately.Repo.preload(activity, :author).author
      company = Operately.Repo.preload(author, :company).company

      parent = ResourceHubEmail.parent(document)

      headline =
        if activity.content["copied_document_id"] do
          gettext("copied the document \"%{document_name}\"", document_name: document.name)
        else
          gettext("added the document \"%{document_name}\"", document_name: document.name)
        end

      %{
        parent_id: parent.id,
        parent_type: parent.type,
        parent_name: parent.name,
        headline: headline,
        excerpt_html: nil,
        excerpt_text: nil,
        item_url: OperatelyWeb.Paths.document_path(company, document) |> OperatelyWeb.Paths.to_url(),
        actor_name: Operately.People.Person.short_name(author),
        occurred_at: activity.inserted_at,
        coalesce_key: nil
      }
    end
  end
end
