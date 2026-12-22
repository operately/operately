defmodule OperatelyEmail.Emails.ReactionReceivedEmail do
  use Gettext, backend: OperatelyWeb.Gettext
  import OperatelyEmail.Mailers.ActivityMailer

  alias Operately.Notifications.ReactionTarget
  alias Operately.People.Person
  alias Operately.Repo
  alias Operately.Updates
  alias OperatelyWeb.Paths

  def send(person, activity) do
    with {:ok, target, emoji_text} <- reaction_details(person, activity.content) do
      author = Repo.preload(activity, :author).author
      company = Repo.preload(person, :company).company

      company
      |> new()
      |> from(author)
      |> to(person)
      |> subject(headline(activity.content.target_type))
      |> assign(:reactors, actor_name(author, length(activity.content.reactor_ids)))
      |> assign(:location, target.name)
      |> assign(:emoji_text, emoji_text)
      |> assign(:cta_url, Paths.to_url(target.path))
      |> render("reaction_received")
    end
  end

  def buffered_item(person, activity) do
    activity = Operately.Activities.cast_content(activity)

    with {:ok, target, emoji_text} <- reaction_details(person, activity.content) do
      author = Repo.preload(activity, :author).author

      %{
        parent_id: target.parent.id,
        parent_type: target.parent.type,
        parent_name: target.parent.name,
        headline: headline(activity.content.target_type),
        excerpt_html: emoji_text |> Phoenix.HTML.html_escape() |> Phoenix.HTML.safe_to_string(),
        excerpt_text: emoji_text,
        item_url: Paths.to_url(target.path),
        actor_name: actor_name(author, length(activity.content.reactor_ids)),
        occurred_at: activity.inserted_at,
        coalesce_key: nil
      }
    end
  end

  defp reaction_details(person, content) do
    with {:ok, target} <- ReactionTarget.destination(person, content),
         emoji_text when emoji_text != "" <- emoji_text(content) do
      {:ok, target, emoji_text}
    else
      _ -> :skip
    end
  end

  defp emoji_text(%{target_id: target_id, target_type: target_type, reactor_ids: reactor_ids}) do
    emojis =
      for %{person_id: person_id, emoji: emoji} <- Updates.list_reactions(target_id, target_type),
          person_id in reactor_ids,
          is_binary(emoji) and String.trim(emoji) != "" do
        emoji
      end

    emojis |> Enum.uniq() |> Enum.join(" ")
  end

  defp headline(:message), do: gettext("Reactions to your message")
  defp headline(:comment), do: gettext("Reactions to your comment")
  defp headline(:goal_update), do: gettext("Reactions to your goal check-in")
  defp headline(:project_check_in), do: gettext("Reactions to your project check-in")
  defp headline(:comment_thread), do: gettext("Reactions to your activity")
  defp headline(:project_retrospective), do: gettext("Reactions to your project retrospective")
  defp headline(:resource_hub_document), do: gettext("Reactions to your document")
  defp headline(:resource_hub_file), do: gettext("Reactions to your file")
  defp headline(:resource_hub_link), do: gettext("Reactions to your link")

  defp actor_name(author, count), do: actor_label(Person.short_name(author), count)

  defp actor_label(author, 1), do: author

  defp actor_label(author, count) do
    ngettext("%{author} and %{count} other person", "%{author} and %{count} other people", count - 1, author: author)
  end
end
