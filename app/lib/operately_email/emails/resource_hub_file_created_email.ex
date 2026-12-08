defmodule OperatelyEmail.Emails.ResourceHubFileCreatedEmail do
  use Gettext, backend: OperatelyWeb.Gettext
  alias Operately.Repo
  alias OperatelyEmail.Emails.ResourceHubEmail
  alias OperatelyWeb.Paths

  def send(person, activity) do
    import OperatelyEmail.Mailers.ActivityMailer

    with [first_file | _] = files <- get_files(activity) do
      author = Repo.preload(activity, :author).author
      company = Repo.preload(author, :company).company

      parent = ResourceHubEmail.parent(first_file)

      company
      |> new()
      |> from(author)
      |> to(person)
      |> subject(subject_text(author, parent, files))
      |> assign(:author, author)
      |> assign(:files, files)
      |> assign(:file_url, OperatelyWeb.Paths.file_path(company, first_file) |> OperatelyWeb.Paths.to_url())
      |> assign(:cta_url, resource_hub_or_folder_path(company, first_file) |> OperatelyWeb.Paths.to_url())
      |> render("resource_hub_file_created")
    else
      [] -> :skip
    end
  end

  def subject_text(author, parent, files) do
    case files do
      [file] ->
        gettext("(%{location}) %{author} uploaded the file \"%{file_name}\"", location: parent.name, author: Operately.People.Person.short_name(author), file_name: file.name)

      _ ->
        ngettext("(%{location}) %{author} uploaded 1 file", "(%{location}) %{author} uploaded %{count} files", length(files), location: parent.name, author: Operately.People.Person.short_name(author))
    end
  end

  def heading(author, files) do
    case files do
      [file] ->
        gettext("%{author} uploaded the file \"%{file_name}\"", author: Operately.People.Person.short_name(author), file_name: file.name)

      _ ->
        ngettext("%{author} uploaded 1 file", "%{author} uploaded %{count} files", length(files), author: Operately.People.Person.short_name(author))
    end
  end

  defp get_files(activity) do
    file_ids = Enum.map(activity.content["files"], &(&1["file_id"]))
    ResourceHubEmail.load_files(file_ids)
  end

  defp resource_hub_or_folder_path(company, file) do
    if file.node.parent_folder_id do
      Paths.folder_path(company, file.node.parent_folder)
    else
      Paths.resource_hub_path(company, file.resource_hub)
    end
  end

  defp find_action(files) when length(files) == 1 do
    gettext("uploaded the file \"%{file_name}\"", file_name: hd(files).name)
  end

  defp find_action(files) do
    ngettext("uploaded 1 file", "uploaded %{count} files", length(files))
  end

  def buffered_item(_person, activity) do
    with [first_file | _] = files <- get_files(activity) do
      author = Operately.Repo.preload(activity, :author).author
      company = Operately.Repo.preload(author, :company).company
      parent = ResourceHubEmail.parent(first_file)
      action = find_action(files)

      %{
        parent_id: parent.id,
        parent_type: parent.type,
        parent_name: parent.name,
        headline: action,
        excerpt_html: nil,
        excerpt_text: nil,
        item_url: resource_hub_or_folder_path(company, first_file) |> Paths.to_url(),
        actor_name: Operately.People.Person.short_name(author),
        occurred_at: activity.inserted_at,
        coalesce_key: nil
      }
    else
      [] -> :skip
    end
  end
end
