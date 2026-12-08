defmodule OperatelyEmail.Emails.ResourceHubLinkDeletedEmail do
  # Email jobs queued before link deletions stopped notifying subscribers.
  def send(_person, _activity), do: :skip
  def buffered_item(_person, _activity), do: :skip
end
