defmodule Operately.Activities.Notifications.GoalDiscussionCreation do
  defdelegate dispatch(activity), to: Operately.Activities.Notifications.DiscussionPosting
end
