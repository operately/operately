defmodule Operately.Support.Features.DiscussionsSteps do
  use Operately.FeatureCase

  alias Operately.Support.Features.UI
  alias Operately.Support.Features.NotificationsSteps
  alias Operately.Support.Features.EmailSteps
  alias Operately.Messages.Message

  @title "This is a discussion"
  @body "This is the body of the discussion."

  step :setup, ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:marketing_space)
    |> Factory.add_space_member(:author, :marketing_space)
    |> Factory.add_space_member(:reader, :marketing_space)
    |> Factory.log_in_person(:author)
  end

  step :given_a_long_discussion_history, ctx do
    board = Operately.Messages.get_messages_board!(space_id: ctx.marketing_space.id)
    ctx = Map.put(ctx, :board, board)

    for index <- 1..41 do
      ctx
      |> Factory.add_message(:discussion, :board, title: "Discussion #{index}", creator: ctx.author)
      |> Map.fetch!(:discussion)
      |> Ecto.Changeset.change(published_at: Operately.Time.days_ago(index))
      |> Repo.update!()
    end

    ctx
  end

  step :open_discussions_from_space, ctx do
    Wallaby.Browser.resize_window(ctx.session, 1280, 720)

    ctx
    |> UI.visit(Paths.space_path(ctx.company, ctx.marketing_space))
    |> UI.click(testid: "messages-tool")
    |> UI.assert_has(testid: "discussions-page")
  end

  step :assert_discussion_count, ctx, count do
    UI.assert_has(ctx, Wallaby.Query.css("[data-test-id^='discussion-list-item-']", count: count))
  end

  step :scroll_to_discussion, ctx, index do
    UI.scroll_to(ctx, testid: "discussion-list-item-discussion-#{index}")
  end

  step :given_comment_access_member, ctx do
    ctx
    |> Factory.add_space_member(:commenter, :marketing_space, permissions: :comment_access)
  end

  step :login_as_commenter, ctx do
    ctx |> UI.login_as(ctx.commenter)
  end

  step :assert_new_discussion_button_not_visible, ctx do
    ctx |> UI.assert_has(testid: "discussions-page") |> UI.refute_has(testid: "new-discussion")
  end

  step :assert_new_discussion_redirects_to_discussion_board, ctx do
    ctx
    |> UI.visit(Paths.space_discussions_new_path(ctx.company, ctx.marketing_space))
    |> UI.assert_page(Paths.space_discussions_path(ctx.company, ctx.marketing_space))
  end

  step :post_a_discussion, ctx do
    ctx
    |> UI.visit(Paths.space_discussions_path(ctx.company, ctx.marketing_space))
    |> UI.click(testid: "new-discussion")
    |> UI.fill(testid: "discussion-title", with: @title)
    |> UI.fill_rich_text(@body)
    |> UI.click(testid: "post-discussion")
  end

  step :assert_discussion_is_posted, ctx do
    ctx = UI.assert_has(ctx, testid: "discussion-page")
    message = last_message(ctx)

    assert message.state == :published

    ctx
    |> UI.assert_page(Paths.message_path(ctx.company, message))
    |> UI.assert_text(@title)
    |> UI.assert_text(@body)
  end

  step :assert_discussion_requires_body, ctx do
    ctx = UI.assert_has(ctx, Wallaby.Query.css("form [role='alert']", minimum: 1))
    refute Repo.get_by(Message, author_id: ctx.author.id, title: @title)
    ctx
  end

  step :assert_discussion_email_sent, ctx do
    ctx
    |> EmailSteps.assert_activity_email_sent(%{
      where: ctx.marketing_space.name,
      to: ctx.reader,
      author: ctx.author,
      action: "posted: #{@title}"
    })
  end

  step :assert_discussion_notification_sent, ctx do
    ctx
    |> UI.login_as(ctx.reader)
    |> NotificationsSteps.assert_discussion_posted(author: ctx.author, title: @title)
  end

  step :assert_discussion_feed_on_space_page, ctx do
    ctx
    |> UI.visit(Paths.space_path(ctx.company, ctx.marketing_space))
    |> UI.assert_text(@title)
    |> UI.assert_text(@body)
  end

  step :start_writting_discussion, ctx do
    ctx
    |> UI.visit(Paths.space_discussions_path(ctx.company, ctx.marketing_space))
    |> UI.click(testid: "new-discussion")
    |> UI.assert_page(Paths.space_discussions_new_path(ctx.company, ctx.marketing_space))
    |> UI.fill(testid: "discussion-title", with: @title)
  end

  step :start_writting_discussion_with_no_title, ctx do
    ctx
    |> UI.visit(Paths.space_discussions_path(ctx.company, ctx.marketing_space))
    |> UI.click(testid: "new-discussion")
    |> UI.assert_page(Paths.space_discussions_new_path(ctx.company, ctx.marketing_space))
  end

  step :fill_discussion_body, ctx do
    UI.fill_rich_text(ctx, @body)
  end

  step :try_to_submit_draft, ctx do
    ctx |> UI.click(testid: "save-as-draft")
  end

  step :assert_validation_error, ctx do
    ctx |> UI.assert_text("Please add a title")
  end

  step :attach_file_to_discussion, ctx do
    # There is no direct way to interact with the file input field in Wallaby
    # so as a workaround, we do two implicit tests:
    #
    # 1. we trigger the click event on the input field, and test if a test flag was set.
    # 2. we upload a file by typing the path in the input field.
    #

    # The file path is based on where the app is running inside of docker.
    # The assumption is the project is mounted at /home/dev/app and that we can access README.md.

    ctx
    |> UI.click(testid: "toolbar-button-add-an-image-or-file")
    |> UI.assert_has(Wallaby.Query.css("[data-test-upload-triggered=true]", visible: false))
    |> UI.upload_file(testid: "attachment-input-field", path: "/home/dev/app/README.md")
    |> UI.sleep(1000)
  end

  step :assert_file_is_added, ctx do
    ctx |> UI.assert_text("README.md")
  end

  step :submit_discussion, ctx do
    ctx
    |> UI.click(testid: "post-discussion")
  end

  step :assert_discussion_is_posted_with_attachment, ctx do
    ctx = UI.assert_has(ctx, testid: "discussion-page")
    message = last_message(ctx)

    ctx
    |> UI.assert_page(Paths.message_path(ctx.company, message))
    |> UI.assert_text(@title)
    |> UI.assert_text("README.md")
  end

  step :given_a_discussion_exists, ctx do
    ctx
    |> UI.visit(Paths.space_discussions_path(ctx.company, ctx.marketing_space))
    |> UI.click(testid: "new-discussion")
    |> UI.fill(testid: "discussion-title", with: "This is a discussion")
    |> UI.fill_rich_text("This is the body of the discussion.")
    |> UI.click(testid: "post-discussion")
    |> UI.assert_has(testid: "discussion-page")
  end

  step :edit_discussion_without_notifying_subscribers, ctx do
    ctx
    |> UI.click(testid: "edit-discussion")
    |> UI.fill(testid: "discussion-title", with: "This is an edited discussion")
    |> UI.fill_rich_text("This is the edited body of the discussion.")
    |> UI.assert_has(css: ~s([data-test-id="subscribe-all"]:checked))
    |> UI.click(testid: "subscribe-no-one")
    |> UI.click(testid: "post-discussion")
    |> UI.assert_has(testid: "discussion-page")
  end

  step :assert_discussion_is_edited, ctx do
    message = last_message(ctx)

    assert message.title == "This is an edited discussion"

    ctx
    |> UI.assert_text("This is an edited discussion")
    |> UI.assert_text("This is the edited body of the discussion")
  end

  step :assert_discussion_edit_has_no_recipients, ctx do
    import Ecto.Query

    message = last_message(ctx)

    activity =
      from(a in Operately.Activities.Activity,
        where: a.action == "discussion_editing" and a.content["discussion_id"] == ^message.id
      )
      |> Repo.one!()

    assert activity.content["edit_notification_recipient_ids"] == []
    ctx
  end

  step :post_a_draft_discussion, ctx do
    ctx
    |> UI.visit(Paths.space_discussions_path(ctx.company, ctx.marketing_space))
    |> UI.click(testid: "new-discussion")
    |> UI.fill(testid: "discussion-title", with: @title)
    |> UI.fill_rich_text(@body)
    |> UI.click(testid: "save-as-draft")
    |> UI.assert_has(testid: "discussion-page")
    |> then(fn ctx ->
      Map.put(ctx, :draft_discussion, last_message(ctx))
    end)
  end

  step :assert_draft_discussion_is_posted, ctx do
    ctx = UI.assert_has(ctx, testid: "discussion-page")
    discussion = last_message(ctx)

    assert discussion.state == :draft
    assert discussion.title == @title

    ctx
  end

  step :assert_draft_is_not_listed_on_space_page, ctx do
    ctx
    |> UI.visit(Paths.space_path(ctx.company, ctx.marketing_space))
    |> UI.click(testid: "messages-tool")
    |> UI.assert_has(testid: "discussions-page")
    |> UI.refute_text(@title)
  end

  step :click_on_continue_editing, ctx do
    ctx
    |> UI.click(testid: "continue-editing")
    |> UI.assert_has(testid: "discussion-edit-page")
  end

  step :modify_the_draft_discussion_and_save, ctx do
    ctx
    |> UI.fill(testid: "discussion-title", with: "This is a draft discussion (edited)")
    |> UI.fill_rich_text("This is the body of the discussion. (edited)")
    |> UI.click(testid: "save-changes")
    |> UI.assert_has(testid: "discussion-page")
  end

  step :select_discussion_schedule, ctx, options \\ [] do
    date = Date.utc_today() |> Date.end_of_month() |> Date.add(1)
    button = Keyword.get(options, :button, "publish-now")

    ctx
    |> UI.click(testid: "#{button}-options")
    |> UI.click(testid: "schedule-for-later")
    |> UI.DateField.select_day_in_inline_calendar(date)
    |> UI.click(testid: "confirm-schedule")
    |> UI.refute_has(testid: "confirm-schedule")
  end

  step :assert_discussion_is_scheduled, ctx do
    ctx = UI.assert_has(ctx, testid: "discussion-page")
    message = last_message(ctx)
    assert message.state == :scheduled
    assert DateTime.compare(message.scheduled_at, DateTime.utc_now()) == :gt

    ctx
    |> UI.assert_page(Paths.message_path(ctx.company, message))
    |> UI.assert_text(@body)
  end

  step :assert_draft_edit_is_saved, ctx, message_name \\ :draft_discussion do
    assert {:ok, discussion} = Message.get(:system, id: ctx[message_name].id)

    assert discussion.state == :draft
    assert is_nil(discussion.scheduled_at)
    assert discussion.title =~ ~r/edited/

    ctx
  end

  step :publish_draft, ctx do
    ctx
    |> UI.click(testid: "publish-now")
    |> UI.assert_has(testid: "discussion-page")
    |> UI.refute_has(testid: "publish-now")
  end

  step :leave_a_comment, ctx do
    message = last_message(ctx)

    ctx
    |> UI.login_as(ctx.reader)
    |> UI.visit(Paths.message_path(ctx.company, message))
    |> UI.click(testid: "add-comment")
    |> UI.fill_rich_text("This is a comment.")
    |> UI.click(testid: "post-comment")
    |> UI.sleep(300)
    |> UI.refute_has(testid: "post-comment")
    |> then(fn ctx ->
      comment = last_comment(ctx)
      Map.put(ctx, :comment, comment)
    end)
  end

  step :assert_comment_notification_and_email_sent, ctx do
    ctx
    |> UI.login_as(ctx.author)
    |> NotificationsSteps.assert_discussion_commented_sent(author: ctx.reader, title: @title)

    ctx
    |> EmailSteps.assert_activity_email_sent(%{
      where: ctx.marketing_space.name,
      to: ctx.author,
      author: ctx.reader,
      action: "commented on: #{@title}"
    })
  end

  step :visit_the_discussion_board, ctx do
    ctx |> UI.visit(Paths.space_discussions_path(ctx.company, ctx.marketing_space))
  end

  step :given_a_draft_discussion_exists, ctx, opts \\ [] do
    ctx
    |> Factory.add_messages_board(:messages_board, :marketing_space)
    |> Factory.add_draft_message(:draft_discussion, :messages_board, [creator: ctx.author] ++ opts)
  end

  step :click_on_continue_editing_last_draft, ctx do
    ctx |> UI.click(testid: "continue-editing-draft")
  end

  step :given_multiple_draft_discussions_exist, ctx do
    ctx
    |> Factory.add_messages_board(:messages_board, :marketing_space)
    |> Factory.add_message(:draft_discussion_1, :messages_board,
      state: :draft,
      creator: ctx.author,
      title: "Draft discussion 1"
    )
    |> Factory.add_message(:draft_discussion_2, :messages_board,
      state: :draft,
      creator: ctx.author,
      title: "Draft discussion 2"
    )
  end

  step :given_a_scheduled_discussion_exists, ctx do
    ctx
    |> Factory.add_messages_board(:messages_board, :marketing_space)
    |> Factory.add_message(:scheduled_discussion, :messages_board,
      state: :scheduled,
      scheduled_at: Operately.Time.days_from_now(1),
      creator: ctx.author,
      title: "Scheduled discussion"
    )
  end

  step :assert_scheduled_discussion_is_in_the_discussion_list, ctx do
    ctx
    |> UI.assert_text("Scheduled discussion")
    |> UI.assert_text("Scheduled")
    |> UI.assert_text("Will be posted on")
  end

  step :assert_scheduled_discussion_is_not_in_drafts, ctx do
    ctx
    |> UI.visit(Paths.space_discussions_drafts_path(ctx.company, ctx.marketing_space))
    |> UI.assert_text("You don't have any drafts.")
    |> UI.refute_text("Scheduled discussion")
  end

  step :assert_scheduled_discussion_is_hidden_from_reader, ctx do
    ctx
    |> UI.login_as(ctx.reader)
    |> UI.visit(Paths.space_discussions_path(ctx.company, ctx.marketing_space))
    |> UI.refute_text("Scheduled discussion")
  end

  step :publish_scheduled_discussion_now, ctx do
    ctx
    |> edit_scheduled_discussion()
    |> UI.click(testid: "publish-now-options")
    |> UI.wait_until_has(testid: "publish-now-option")
    |> UI.click(testid: "publish-now-option")
    |> UI.assert_page(Paths.message_path(ctx.company, ctx.scheduled_discussion))
  end

  step :save_scheduled_discussion_as_draft, ctx do
    ctx
    |> edit_scheduled_discussion()
    |> UI.click(testid: "publish-now-options")
    |> UI.wait_until_has(testid: "save-as-draft-option")
    |> UI.click(testid: "save-as-draft-option")
    |> UI.assert_page(Paths.message_path(ctx.company, ctx.scheduled_discussion))
  end

  defp edit_scheduled_discussion(ctx) do
    ctx
    |> UI.login_as(ctx.author)
    |> UI.visit(Paths.space_discussions_path(ctx.company, ctx.marketing_space))
    |> UI.wait_until_text("Scheduled discussion")
    |> UI.click_text("Scheduled discussion")
    |> UI.assert_page(Paths.message_path(ctx.company, ctx.scheduled_discussion))
    |> UI.wait_until_has(testid: "edit-discussion")
    |> UI.click(testid: "edit-discussion")
    |> UI.wait_until_has(testid: "discussion-edit-page")
    |> UI.wait_until_has(testid: "publish-now-options")
  end

  step :assert_scheduled_discussion_is_published, ctx do
    {:ok, message} = Message.get(:system, id: ctx.scheduled_discussion.id)
    assert message.state == :published

    ctx
    |> UI.assert_page(Paths.message_path(ctx.company, message))
    |> UI.assert_text("Scheduled discussion")
  end

  step :assert_scheduled_discussion_is_a_draft, ctx do
    {:ok, message} = Message.get(:system, id: ctx.scheduled_discussion.id)
    assert message.state == :draft
    assert message.scheduled_at == nil

    ctx
    |> UI.assert_page(Paths.message_path(ctx.company, message))
    |> UI.assert_text("Scheduled discussion")
  end

  step :click_on_continue_editing_draft, ctx do
    ctx
    |> UI.click(testid: "continue-editing-draft")
    |> UI.click(testid: "discussion-list-item-draft-discussion-1")
  end

  step :edit_and_publish_draft, ctx do
    ctx
    |> UI.click(testid: "continue-editing")
    |> UI.assert_has(testid: "discussion-edit-page")
    |> UI.fill(testid: "discussion-title", with: "This is a draft discussion (edited)")
    |> UI.fill_rich_text("This is the body of the discussion. (edited)")
    |> UI.click(testid: "publish-now")
    |> UI.assert_has(testid: "discussion-page")
  end

  step :assert_edited_discussion_is_posted, ctx do
    message = last_message(ctx)

    assert message.state == :published

    ctx
    |> UI.assert_page(Paths.message_path(ctx.company, message))
    |> UI.assert_text("This is a draft discussion (edited)")
    |> UI.assert_text("This is the body of the discussion. (edited)")
  end

  step :assert_edited_discussion_email_feed_and_notification_sent, ctx do
    ctx
    |> EmailSteps.assert_activity_email_sent(%{
      where: ctx.marketing_space.name,
      to: ctx.reader,
      author: ctx.author,
      action: "posted: This is a draft discussion (edited)"
    })
    |> UI.visit(Paths.space_path(ctx.company, ctx.marketing_space))
    |> UI.assert_text("This is a draft discussion (edited)")
    |> UI.assert_text("This is the body of the discussion. (edited)")
    |> UI.login_as(ctx.reader)
    |> NotificationsSteps.assert_discussion_posted(author: ctx.author, title: "This is a draft discussion (edited)")
  end

  step :click_on_share_draft_link, ctx do
    UI.click(ctx, testid: "share-link")
  end

  step :assert_link_is_visible, ctx do
    UI.assert_text(ctx, Paths.message_path(ctx.company, last_message(ctx)))
  end

  step :open_draft_editor_as_reader, ctx do
    ctx
    |> UI.login_as(ctx.reader)
    |> UI.visit(Paths.message_path(ctx.company, ctx.draft_discussion) <> "/edit")
    |> UI.assert_has(testid: "discussion-edit-page")
  end

  step :assert_publish_and_discard_are_hidden, ctx do
    ctx
    |> UI.refute_has(testid: "publish-now")
    |> UI.refute_has(testid: "publish-now-options")
    |> UI.refute_has(testid: "discard-draft")
  end

  step :rename_and_save_draft, ctx do
    ctx
    |> UI.fill(testid: "discussion-title", with: "This is a draft discussion (edited)")
    |> UI.click(testid: "save-changes")
    |> UI.assert_has(testid: "discussion-page")
  end

  step :schedule_open_draft_as_author, ctx do
    {:ok, discussion} =
      Operately.Operations.DiscussionEditing.run(ctx.author, ctx.draft_discussion, %{
        state: :scheduled,
        scheduled_at: Operately.Time.days_from_now(1)
      })

    Map.put(ctx, :scheduled_discussion, discussion)
  end

  step :assert_draft_edit_preserved_schedule, ctx do
    discussion = Repo.reload!(ctx.scheduled_discussion)
    assert discussion.state == :scheduled
    assert discussion.scheduled_at == ctx.scheduled_discussion.scheduled_at
    assert discussion.title =~ ~r/edited/
    ctx
  end

  step :discard_draft_from_options_menu, ctx do
    ctx
    |> UI.click(testid: "options-button")
    |> UI.click(testid: "discard-draft")
    |> UI.click(testid: "submit")
    |> UI.assert_has(testid: "discussions-page")
  end

  step :open_draft_editor_as_space_admin, ctx do
    ctx
    |> UI.login_as(ctx.creator)
    |> UI.visit(Paths.message_path(ctx.company, ctx.draft_discussion) <> "/edit")
    |> UI.assert_has(testid: "discussion-edit-page")
  end

  step :discard_draft_from_editor, ctx do
    ctx
    |> UI.click(testid: "discard-draft")
    |> UI.click(testid: "cancel")
    |> UI.refute_has(testid: "cancel")
    |> UI.click(testid: "discard-draft")
    |> UI.click(testid: "submit")
    |> UI.assert_has(testid: "discussions-page")
  end

  step :discard_draft_from_drafts_list, ctx do
    ctx
    |> UI.visit(Paths.space_discussions_drafts_path(ctx.company, ctx.marketing_space))
    |> UI.click(testid: "discussion-draft-options-this-is-a-discussion")
    |> UI.click(testid: "discard-draft-this-is-a-discussion")
    |> UI.click(testid: "submit")
    |> UI.refute_has(testid: "discussion-draft-options-this-is-a-discussion")
    |> UI.assert_has(testid: "discussions-page")
  end

  step :assert_draft_discussion_is_discarded, ctx, message_name \\ :draft_discussion do
    refute Operately.Repo.get(Operately.Messages.Message, ctx[message_name].id)

    ctx
  end

  step :assert_draft_is_not_in_drafts_list, ctx, title \\ @title do
    ctx
    |> UI.visit(Paths.space_discussions_drafts_path(ctx.company, ctx.marketing_space))
    |> UI.refute_text(title)
  end

  step :delete_discussion, ctx do
    message = last_message(ctx)

    ctx
    |> UI.visit(Paths.message_path(ctx.company, message))
    |> UI.click(testid: "options-button")
    |> UI.click(testid: "delete-discussion")
    |> UI.assert_has(testid: "discussions-page")
    |> Map.put(:deleted_discussion, message)
  end

  step :assert_discussion_is_deleted, ctx do
    message = ctx.deleted_discussion

    ctx
    |> UI.visit(Paths.space_discussions_path(ctx.company, ctx.marketing_space))
    |> UI.refute_text(message.title)
  end

  step :assert_discussion_feed_events, ctx do
    message = ctx.deleted_discussion

    ctx
    |> UI.visit(Paths.space_path(ctx.company, ctx.marketing_space))
    |> UI.assert_feed_item(ctx.creator, "posted #{message.title}")
    |> UI.assert_feed_item(ctx.creator, "deleted: #{message.title}")
  end

  step :assert_comment_is_listed_in_the_feed, ctx do
    ctx
    |> UI.visit(Paths.space_path(ctx.company, ctx.marketing_space))
    |> UI.assert_feed_item(ctx.reader, "commented on #{@title}")
    |> UI.visit(Paths.feed_path(ctx.company))
    |> UI.assert_feed_item(ctx.reader, "commented on #{@title}")
  end

  step :delete_comment, ctx do
    ctx
    |> UI.assert_text("This is a comment.")
    |> UI.click(testid: "comment-options")
    |> UI.click(testid: "delete-comment")
    |> UI.sleep(300)
  end

  step :assert_comment_deleted, ctx do
    ctx
    |> UI.refute_has(testid: "comment-#{ctx.comment.id}")
  end

  step :set_page_reload_marker, ctx do
    UI.execute("set_page_reload_marker", ctx, fn session ->
      Wallaby.Browser.execute_script(session, "window.discussionPageReloadMarker = true")
    end)
  end

  step :assert_page_was_not_reloaded, ctx do
    UI.execute("assert_page_was_not_reloaded", ctx, fn session ->
      Wallaby.Browser.execute_script(session, "return window.discussionPageReloadMarker === true", fn present ->
        assert present
      end)
    end)
  end

  step :return_to_discussion_board, ctx do
    ctx
    |> UI.click(css: "a[href='#{Paths.space_discussions_path(ctx.company, ctx.marketing_space)}']")
    |> UI.assert_has(testid: "discussions-page")
  end

  step :open_posted_discussion, ctx do
    ctx
    |> UI.click(testid: "discussion-list-item-this-is-a-discussion")
    |> UI.assert_has(testid: "discussion-page")
  end

  step :assert_published_on_cached_board, ctx do
    ctx
    |> return_to_discussion_board()
    |> UI.assert_has(testid: "discussion-list-item-this-is-a-discussion")
    |> UI.refute_has(testid: "continue-editing-draft")
  end

  step :assert_edit_on_cached_board, ctx do
    ctx
    |> return_to_discussion_board()
    |> UI.assert_has(testid: "discussion-list-item-this-is-an-edited-discussion")
    |> UI.refute_has(testid: "discussion-list-item-this-is-a-discussion")
  end

  step :comment_as_author, ctx do
    ctx
    |> UI.click(testid: "add-comment")
    |> UI.fill_rich_text("This is a comment.")
    |> UI.click(testid: "post-comment")
    |> UI.refute_has(testid: "post-comment")
    |> UI.assert_has(css: "div[id][data-test-id^='comment-']")
  end

  step :assert_comment_count_on_cached_board, ctx, count do
    ctx = return_to_discussion_board(ctx)

    if count == 0 do
      UI.refute_has(ctx, css: "[data-test-id='discussion-comment-count'] svg")
    else
      UI.assert_text(ctx, "#{count}", testid: "discussion-comment-count")
    end
  end

  step :add_discussion_reaction, ctx do
    ctx
    |> UI.click(css: "[data-test-id='discussion-reactions'] [aria-haspopup='dialog']")
    |> UI.click(testid: "reaction-👍-button")
    |> UI.assert_has(css: "[data-test-id='discussion-reactions'] [data-reaction-item]")
  end

  step :assert_discussion_reaction, ctx do
    UI.assert_has(ctx, css: "[data-test-id='discussion-reactions'] [data-reaction-item]")
  end

  step :remove_discussion_reaction, ctx do
    ctx
    |> UI.click(css: "[data-test-id='discussion-reactions'] [data-reaction-item]")
    |> UI.click(css: "[data-test-id='discussion-reactions'] [title='Remove reaction']")
    |> assert_no_discussion_reaction()
  end

  step :assert_no_discussion_reaction, ctx do
    UI.refute_has(ctx, css: "[data-test-id='discussion-reactions'] [data-reaction-item]")
  end

  step :open_discussion_with_unread_notification, ctx do
    import Ecto.Query

    message = last_message(ctx)

    notification =
      Operately.Repo.one!(
        from n in Operately.Notifications.Notification,
          join: a in assoc(n, :activity),
          where: n.person_id == ^ctx.reader.id and a.action == "discussion_posting"
      )

    refute notification.read

    ctx =
      ctx
      |> UI.login_as(ctx.reader)
      |> UI.visit(Paths.message_path(ctx.company, message))
      |> UI.assert_has(testid: "discussion-page")

    Map.put(ctx, :discussion_notification, notification)
  end

  step :assert_discussion_notification_read, ctx do
    ctx =
      ctx
      |> return_to_discussion_board()
      |> open_posted_discussion()
      |> UI.assert_has(testid: "unsubscribe")

    assert Operately.Repo.reload!(ctx.discussion_notification).read
    ctx
  end

  #
  # Utilities
  #

  defp last_message(ctx, attempts \\ 3) do
    import Ecto.Query
    message = Operately.Repo.one(from m in Operately.Messages.Message, order_by: [desc: m.updated_at], limit: 1)

    cond do
      message ->
        message

      attempts <= 0 ->
        raise "Could not find the last message"

      true ->
        :timer.sleep(300)
        last_message(ctx, attempts - 1)
    end
  end

  defp last_comment(ctx) do
    message = last_message(ctx)
    Operately.Updates.list_comments(message.id, :message) |> List.last()
  end
end
