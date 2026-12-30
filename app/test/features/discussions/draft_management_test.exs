defmodule Operately.Features.Discussions.DraftManagementTest do
  use Operately.FeatureCase

  alias Operately.Support.Features.DiscussionsSteps, as: Steps

  setup ctx, do: Steps.setup(ctx)

  feature "a collaborator can save a draft without publishing it", ctx do
    ctx
    |> Steps.given_a_draft_discussion_exists(body: %{type: "doc", content: [%{type: "paragraph"}]})
    |> Steps.open_draft_editor_as_reader()
    |> Steps.assert_publish_and_discard_are_hidden()
    |> Steps.rename_and_save_draft()
    |> Steps.assert_draft_edit_is_saved()
  end

  feature "discard a draft discussion from the options menu", ctx do
    ctx
    |> Steps.post_a_draft_discussion()
    |> Steps.discard_draft_from_options_menu()
    |> Steps.assert_draft_discussion_is_discarded()
    |> Steps.assert_draft_is_not_in_drafts_list()
  end

  feature "a space admin can discard another person's draft from the editor", ctx do
    ctx
    |> Steps.given_a_draft_discussion_exists()
    |> Steps.open_draft_editor_as_space_admin()
    |> Steps.discard_draft_from_editor()
    |> Steps.assert_draft_discussion_is_discarded()
  end

  feature "discard a draft discussion from the drafts list", ctx do
    ctx
    |> Steps.post_a_draft_discussion()
    |> Steps.discard_draft_from_drafts_list()
    |> Steps.assert_draft_discussion_is_discarded()
    |> Steps.assert_draft_is_not_in_drafts_list()
  end
end
