defmodule Operately.Activities.Notifications.ResourceHubFileCreated do
  alias Operately.ResourceHubs.Notifications

  def dispatch(activity) do
    # Use the first surviving file to resolve subscribers for the upload.
    file_ids = Enum.map(activity.content["files"], & &1["file_id"])

    Notifications.get_file_subscribers(file_ids, ignore: [activity.author_id])
    |> Enum.map(fn person_id ->
      %{
        person_id: person_id,
        activity_id: activity.id,
        should_send_email: true,
      }
    end)
    |> Operately.Notifications.bulk_create()
  end
end
