defmodule Operately.Activities.Notifications.TaskDescriptionChange do
  @moduledoc """
  Notifies people mentioned in the updated description who can view the task.
  The author of the activity is excluded.
  """

  alias Operately.Activities.Notifications.MentionedPeople
  alias Operately.Tasks.Task

  def dispatch(%{content: %{"task_id" => task_id, "description" => description}} = activity) do
    description
    |> MentionedPeople.ids()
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
