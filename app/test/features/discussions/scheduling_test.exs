defmodule Operately.Features.Discussions.SchedulingTest do
  use Operately.FeatureCase

  alias Operately.Support.Features.DiscussionsSteps, as: Steps

  setup ctx, do: Steps.setup(ctx)

  feature "saving a draft after picking a schedule keeps it unscheduled", ctx do
    ctx
    |> Steps.post_a_draft_discussion()
    |> Steps.click_on_continue_editing()
    |> Steps.select_discussion_schedule()
    |> Steps.modify_the_draft_discussion_and_save()
    |> Steps.assert_draft_edit_is_saved()
  end

  feature "scheduled discussion is shown in the discussion list for its author", ctx do
    ctx
    |> Steps.given_a_scheduled_discussion_exists()
    |> Steps.visit_the_discussion_board()
    |> Steps.assert_scheduled_discussion_is_in_the_discussion_list()
    |> Steps.assert_scheduled_discussion_is_not_in_drafts()
    |> Steps.assert_scheduled_discussion_is_hidden_from_reader()
  end

  feature "scheduled discussion can be published immediately", ctx do
    ctx
    |> Steps.given_a_scheduled_discussion_exists()
    |> Steps.publish_scheduled_discussion_now()
    |> Steps.assert_scheduled_discussion_is_published()
  end

  feature "scheduled discussion can be saved as a draft", ctx do
    ctx
    |> Steps.given_a_scheduled_discussion_exists()
    |> Steps.save_scheduled_discussion_as_draft()
    |> Steps.assert_scheduled_discussion_is_a_draft()
  end

  feature "a collaborator's edit preserves a schedule set while the draft was open", ctx do
    ctx
    |> Steps.given_a_draft_discussion_exists()
    |> Steps.open_draft_editor_as_reader()
    |> Steps.schedule_open_draft_as_author()
    |> Steps.rename_and_save_draft()
    |> Steps.assert_draft_edit_preserved_schedule()
  end
end
