defmodule Operately.Activities.Notifications.GoalDiscussionEditing do
  defdelegate dispatch(activity), to: Operately.Activities.Notifications.DiscussionEditing
end
