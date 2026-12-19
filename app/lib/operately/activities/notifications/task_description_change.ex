defmodule Operately.Activities.Notifications.TaskDescriptionChange do
  @moduledoc """
  Notifies newly mentioned people who can view the task.
  The author of the activity is excluded.
  """

  alias Operately.Activities.Notifications.MentionedPeople
  alias Operately.Tasks.Task

  def dispatch(%{content: %{"task_id" => task_id} = content} = activity) do
    # Activities queued before the change only have the full description.
    added_mention_ids = content["added_mention_ids"] || MentionedPeople.ids(content["description"])

    added_mention_ids
    |> Enum.reject(&(&1 == activity.author_id))
    |> Task.authorized_person_ids(id: task_id)
    |> Enum.map(fn person_id ->
      %{
        person_id: person_id,
        activity_id: activity.id,
        should_send_email: true
      }
    end)
    |> Operately.Notifications.bulk_create()
  end
end
