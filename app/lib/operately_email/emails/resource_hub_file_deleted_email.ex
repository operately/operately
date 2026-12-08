defmodule OperatelyEmail.Emails.ResourceHubFileDeletedEmail do
  # Email jobs queued before file deletions stopped notifying subscribers.
  def send(_person, _activity), do: :skip
  def buffered_item(_person, _activity), do: :skip
end
