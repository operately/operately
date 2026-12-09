defmodule Operately.Features.RichTextResourceLinksTest do
  use Operately.FeatureCase
  alias Operately.Support.Features.RichTextResourceLinksSteps, as: Steps

  setup ctx, do: Steps.setup(ctx)

  feature "paste a project section link, see its title, save and reopen", ctx do
    ctx
    |> Steps.link_to_project_section()
    |> Steps.edit_document()
    |> Steps.paste_link()
    |> Steps.assert_editor_title()
    |> Steps.save_document()
    |> Steps.assert_persisted_url()
    |> Steps.assert_rendered_title()
    |> Steps.follow_saved_link("docs-and-files-tab")
    |> Steps.edit_document()
    |> Steps.assert_editor_title()
  end

  feature "saving before the lookup finishes preserves the task URL and resolves its title", ctx do
    ctx
    |> Steps.link_to_task()
    |> Steps.edit_document()
    |> Steps.paste_and_save_immediately()
    |> Steps.assert_persisted_url()
    |> Steps.assert_rendered_title()
    |> Steps.follow_saved_link("task-header")
    |> Steps.edit_document()
    |> Steps.assert_editor_title()
  end
end
