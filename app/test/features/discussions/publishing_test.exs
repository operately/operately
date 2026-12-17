defmodule Operately.Features.Discussions.PublishingTest do
  use Operately.FeatureCase

  alias Operately.Support.Features.DiscussionsSteps, as: Steps

  setup ctx, do: Steps.setup(ctx)

  feature "scrolling near the end of the board appends older discussions", ctx do
    ctx
    |> Steps.given_a_long_discussion_history()
    |> Steps.open_discussions_from_space()
    |> Steps.assert_discussion_count(20)
    |> Steps.scroll_to_discussion(20)
    |> Steps.assert_discussion_count(40)
    |> Steps.scroll_to_discussion(40)
    |> Steps.assert_discussion_count(41)
  end

  feature "a title-only discussion can be saved as a draft but cannot be posted", ctx do
    ctx
    |> Steps.start_writting_discussion()
    |> Steps.submit_discussion()
    |> Steps.assert_discussion_requires_body()
    |> Steps.try_to_submit_draft()
    |> Steps.assert_draft_discussion_is_posted()
  end

  feature "a new discussion needs a body before it can be scheduled", ctx do
    ctx
    |> Steps.start_writting_discussion()
    |> Steps.select_discussion_schedule(button: "post-discussion")
    |> Steps.submit_discussion()
    |> Steps.assert_discussion_requires_body()
    |> Steps.fill_discussion_body()
    |> Steps.submit_discussion()
    |> Steps.assert_discussion_is_scheduled()
  end

  feature "edit draft and publish (from the edit draft page)", ctx do
    ctx
    |> Steps.post_a_draft_discussion()
    |> Steps.edit_and_publish_draft()
    |> Steps.assert_edited_discussion_is_posted()
    |> Steps.assert_edited_discussion_email_feed_and_notification_sent()
  end

  feature "post a discussion", ctx do
    ctx
    |> Steps.post_a_discussion()
    |> Steps.assert_discussion_is_posted()
    |> Steps.assert_discussion_email_sent()
    |> Steps.assert_discussion_feed_on_space_page()
    |> Steps.assert_discussion_notification_sent()
  end

  feature "edit a posted discussion without notifying subscribers", ctx do
    ctx
    |> Steps.given_a_discussion_exists()
    |> Steps.set_page_reload_marker()
    |> Steps.assert_published_on_cached_board()
    |> Steps.open_posted_discussion()
    |> Steps.edit_discussion_without_notifying_subscribers()
    |> Steps.assert_discussion_is_edited()
    |> Steps.assert_discussion_edit_has_no_recipients()
    |> Steps.assert_edit_on_cached_board()
    |> Steps.assert_page_was_not_reloaded()
  end

  feature "attach a file to a discussion", ctx do
    ctx
    |> Steps.start_writting_discussion()
    |> Steps.attach_file_to_discussion()
    |> Steps.assert_file_is_added()
    |> Steps.submit_discussion()
    |> Steps.assert_discussion_is_posted_with_attachment()
  end

  feature "delete a discussion", ctx do
    ctx
    |> Steps.given_a_discussion_exists()
    |> Steps.delete_discussion()
    |> Steps.assert_discussion_is_deleted()
    |> Steps.assert_discussion_feed_events()
  end
end
