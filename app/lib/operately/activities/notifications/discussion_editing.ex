defmodule Operately.Activities.Notifications.DiscussionEditing do
  alias Operately.Messages.Notifications

  def dispatch(%{content: %{"edit_notification_recipient_ids" => [_ | _] = ids}} = activity) do
    selected_ids = MapSet.new(ids)

    activity.content["discussion_id"]
    |> Notifications.edit_subscriber_ids(ignore: [activity.author_id])
    |> Enum.filter(&MapSet.member?(selected_ids, &1))
    |> Enum.map(&%{person_id: &1, activity_id: activity.id, should_send_email: true})
    |> Operately.Notifications.bulk_create()
  end

  def dispatch(_activity), do: {:ok, []}
end
