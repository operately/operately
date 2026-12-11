defmodule Operately.Features.GoalDiscussionsTest do
  use Operately.FeatureCase

  alias Operately.Support.Features.GoalDiscussionsSteps, as: Steps

  setup ctx, do: Steps.setup(ctx)

  @discussion_params %{title: "New goal discussion", message: "Let's do this!"}

  @tag login_as: :champion
  feature "author saves, reopens, edits and discards a private draft", ctx do
    ctx
    |> Steps.save_private_draft()
    |> Steps.verify_private_as_reviewer()
    |> Steps.reopen_draft()
    |> Steps.discard_draft()
  end

  @tag login_as: :champion
  feature "author schedules, reschedules and returns to draft", ctx do
    ctx
    |> Steps.save_private_draft()
    |> Steps.reopen_draft()
    |> Steps.schedule_draft(7)
    |> Steps.reschedule_discussion(9)
    |> Steps.return_to_draft()
  end

  @tag login_as: :champion
  feature "a scheduled discussion becomes visible and notifies its recipients once on publication", ctx do
    ctx
    |> Steps.create_scheduled_discussion()
    |> Steps.verify_private_as_reviewer()
    |> Steps.publish_and_verify_delivery()
  end

  @tag login_as: :champion
  feature "start a new goal discussion", ctx do
    ctx
    |> Steps.start_new_discussion(@discussion_params)
    |> Steps.assert_discussion_submitted(@discussion_params)
    |> Steps.assert_discussion_submitted_email_sent()
    |> Steps.assert_discussion_submitted_feed_posted()
    |> Steps.assert_discussion_submitted_notification_sent()
    |> Steps.open_discussion_and_assert_notification_read()
  end

  @tag login_as: :champion
  feature "edit a posted discussion", ctx do
    edits = %{title: "Updated goal discussion", message: "Let's do this updated!"}

    ctx
    |> Steps.start_new_discussion(@discussion_params)
    |> Steps.assert_discussion_submitted(@discussion_params)
    |> Steps.edit_discussion(edits)
    |> Steps.assert_discusssion_edited(edits)
    |> Steps.revisit_edited_discussion(edits)
    |> Steps.open_edit_notification()
  end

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

  @tag login_as: :champion
  feature "navigation has complete breadcrumb", ctx do
    ctx
    |> Steps.start_new_discussion(@discussion_params)
    |> Steps.assert_navigation_shows_space_and_goal()
    |> Steps.navigate_to_goal_from_discussion()
    |> Steps.assert_goal_discussions_tab()
  end

  describe "goal discussions pages preload access" do
    @tag login_as: :champion
    feature "goal discussion new page hides space navigation when space is not accessible", ctx do
      ctx
      |> Steps.given_goal_in_secret_space_for_champion()
      |> Steps.visit_new_discussion_page()
      |> Steps.assert_goal_discussion_new_navigation_without_space()
    end

    @tag login_as: :champion
    feature "creating a goal discussion works when space is not accessible", ctx do
      params = %{title: "New goal discussion", message: "Let's do this!", goal_key: :secret_goal}

      ctx
      |> Steps.given_goal_in_secret_space_for_champion()
      |> Steps.start_new_discussion(params)
      |> Steps.assert_goal_discussion_navigation_without_space()
    end
  end
end
