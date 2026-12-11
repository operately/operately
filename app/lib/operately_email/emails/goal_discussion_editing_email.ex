defmodule OperatelyEmail.Emails.GoalDiscussionEditingEmail do
  defdelegate send(person, activity), to: OperatelyEmail.Emails.DiscussionEditingEmail
  defdelegate buffered_item(person, activity), to: OperatelyEmail.Emails.DiscussionEditingEmail
end
