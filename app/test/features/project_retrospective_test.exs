defmodule Operately.Features.ProjectRetrospectiveTest do
  use Operately.FeatureCase
  alias Operately.Support.Features.ProjectRetrospectiveSteps, as: Steps

  setup ctx, do: Steps.setup(ctx)

  @tag login_as: :contributor
  feature "closing a project and submitting a retrospective", ctx do
    params = %{
      "author" => ctx.contributor,
      "notes" => "We built the thing",
    }

    ctx
    |> Steps.assert_logged_in_contributor_has_edit_access()
    |> Steps.initiate_project_closing()
    |> Steps.fill_in_retrospective(params)
    |> Steps.submit_retrospective()
    |> Steps.assert_project_retrospective_posted(params)
    |> Steps.assert_view_navigation()
    |> Steps.follow_space_navigation()
    |> Steps.visit_retrospective_page()
    |> Steps.follow_work_map_navigation()
    |> Steps.visit_retrospective_page()
    |> Steps.follow_project_navigation()
    |> Steps.visit_retrospective_page()
    |> Steps.assert_email_sent()
    |> Steps.assert_notification_sent()
  end

  @tag login_as: :contributor
  feature "project can't be closed without filling in the retrospective", ctx do
    ctx
    |> Steps.assert_logged_in_contributor_has_edit_access()
    |> Steps.initiate_project_closing()
    |> Steps.submit_invalid_retrospective()
    |> Steps.assert_retrospective_error()
  end

  @tag login_as: :contributor
  feature "edit project retrospective", ctx do
    params = %{
      "author" => ctx.contributor,
      "notes" => "We built the thing",
    }
    edited_notes = "We built the thing (edited)"

    ctx
    |> Steps.assert_logged_in_contributor_has_edit_access()
    |> Steps.initiate_project_closing()
    |> Steps.fill_in_retrospective(params)
    |> Steps.submit_retrospective()
    |> Steps.assert_project_retrospective_posted(params)
    |> Steps.edit_project_retrospective(edited_notes)
    |> Steps.assert_edit_navigation()
    |> Steps.follow_retrospective_navigation()
    |> Steps.edit_project_retrospective(edited_notes)
    |> Steps.submit_retrospective()
    |> Steps.assert_project_retrospective_edited(edited_notes)
  end

  @tag login_as: :contributor
  feature "retrospective navigation hides an inaccessible parent space", ctx do
    ctx
    |> Steps.create_retrospective_in_inaccessible_space()
    |> Steps.visit_secret_retrospective_page()
    |> Steps.assert_view_navigation_without_space()
    |> Steps.visit_secret_retrospective_edit_page()
    |> Steps.assert_edit_navigation_without_space()
    |> Steps.follow_retrospective_navigation(:secret_project)
    |> Steps.follow_work_map_navigation(:secret_project)
  end

  @tag login_as: :contributor
  feature "comment on project retrospective", ctx do
    params = %{
      "author" => ctx.contributor,
      "notes" => "We built the thing",
    }

    ctx
    |> Steps.assert_logged_in_contributor_has_edit_access()
    |> Steps.initiate_project_closing()
    |> Steps.fill_in_retrospective(params)
    |> Steps.submit_retrospective()
    |> Steps.assert_logged_in_contributor_has_comment_access()
    |> Steps.visit_retrospective_page()
    |> Steps.leave_comment("This is a comment.")
    |> Steps.assert_comment_present()
  end

  @tag login_as: :contributor
  feature "delete comment from retrospective", ctx do
    params = %{
      "author" => ctx.contributor,
      "notes" => "We built the thing",
    }

    ctx
    |> Steps.assert_logged_in_contributor_has_edit_access()
    |> Steps.initiate_project_closing()
    |> Steps.fill_in_retrospective(params)
    |> Steps.submit_retrospective()
    |> Steps.assert_logged_in_contributor_has_comment_access()
    |> Steps.visit_retrospective_page()
    |> Steps.leave_comment("This is a comment.")
    |> Steps.delete_comment()
    |> Steps.assert_comment_deleted()
    |> Steps.assert_retrospective_comment_visible_on_feed_after_deletion()
  end
end
