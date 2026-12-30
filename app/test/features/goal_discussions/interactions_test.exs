defmodule Operately.Features.GoalDiscussions.InteractionsTest do
  use Operately.FeatureCase

  alias Operately.Support.Features.GoalDiscussionsSteps, as: Steps

  setup ctx, do: Steps.setup(ctx)

  @discussion_params %{title: "New goal discussion", message: "Let's do this!"}

  @tag login_as: :champion
  feature "reactions and subscriptions persist on the discussion", ctx do
    ctx
    |> Steps.start_new_discussion(@discussion_params)
    |> Steps.react_and_unsubscribe()
    |> Steps.revisit_and_assert_interactions()
  end

  @tag login_as: :champion
  feature "commenting on a posted discussion", ctx do
    ctx
    |> Steps.start_new_discussion(@discussion_params)
    |> Steps.comment_on_discussion("Great idea!")
    |> Steps.assert_comment_submitted("Great idea!")
    |> Steps.assert_comment_submitted_email_sent()
    |> Steps.assert_comment_submitted_feed_posted()
    |> Steps.assert_comment_submitted_notification_sent()
  end

  @tag login_as: :champion
  feature "historical notifications open the migrated discussion and its original reply", ctx do
    ctx
    |> Steps.migrate_discussion_with_existing_notifications()
    |> Steps.open_migrated_discussion_notifications()
  end

  @tag login_as: :champion
  feature "delete comment from discussion", ctx do
    ctx
    |> Steps.start_new_discussion(%{title: "Test Discussion", message: "Test message"})
    |> Steps.leave_comment("This is a comment")
    |> Steps.delete_comment("This is a comment")
    |> Steps.assert_comment_deleted()
    |> Steps.assert_comment_feed_posted_after_deletion()
  end
end
