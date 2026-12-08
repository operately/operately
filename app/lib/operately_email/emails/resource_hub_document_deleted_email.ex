defmodule OperatelyEmail.Emails.ResourceHubDocumentDeletedEmail do
  # Email jobs queued before document deletions stopped notifying subscribers.
  def send(_person, _activity), do: :skip
  def buffered_item(_person, _activity), do: :skip
end
