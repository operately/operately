defmodule Operately.Activities.Notifications.ResourceHubDocumentEdited do
  alias Operately.Activities.Notifications.MentionedPeople
  alias Operately.ResourceHubs.{Document, Notifications}

  def dispatch(activity) do
    activity
    |> recipient_ids()
    |> Enum.map(fn person_id ->
      %{
        person_id: person_id,
        activity_id: activity.id,
        should_send_email: true
      }
    end)
    |> Operately.Notifications.bulk_create()
  end

  defp recipient_ids(%{content: %{"edit_notification_recipient_ids" => []}}), do: []

  defp recipient_ids(%{content: %{"edit_notification_recipient_ids" => ids}} = activity) when is_list(ids) do
    selected_ids = MapSet.new(ids)

    activity.content["document_id"]
    |> Notifications.get_document_edit_subscribers(ignore: [activity.author_id])
    |> Enum.filter(&MapSet.member?(selected_ids, &1))
  end

  # Fallback for older activities that don't specify recipient IDs.
  defp recipient_ids(activity) do
    with {:ok, document} <- Document.get(:system, id: activity.content["document_id"]) do
      document.id
      |> Notifications.get_document_subscribers(ignore: [activity.author_id])
      |> MentionedPeople.only_current_mentions(activity.content["content"] || document.content)
    else
      {:error, :not_found} -> []
    end
  end
end
