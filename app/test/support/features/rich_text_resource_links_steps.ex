defmodule Operately.Support.Features.RichTextResourceLinksSteps do
  use Operately.FeatureCase

  def setup(ctx) do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_project(:project, :space, name: "Website launch")
    |> Factory.add_resource_hub(:hub, :space, :creator)
    |> Factory.add_document(:document, :hub)
    |> Factory.preload(:document, :resource_hub)
    |> Factory.log_in_person(:creator)
  end

  step :link_to_project_section, ctx do
    ctx = Factory.add_resource_hub(ctx, :project_hub, :project, :creator)
    path = Paths.project_path(ctx.company, ctx.project, tab: "docs-and-files")
    link_to(ctx, path, "Website launch - Docs & Files")
  end

  step :link_to_task, ctx do
    ctx = ctx |> Factory.add_project_milestone(:milestone, :project) |> Factory.add_project_task(:task, :milestone, name: "Send launch brief")
    path = Paths.task_path(ctx.company, ctx.task)
    link_to(ctx, path, "Website launch - Send launch brief")
  end

  step :edit_document, ctx do
    ctx |> UI.visit(Paths.edit_document_path(ctx.company, ctx.document)) |> UI.assert_has(css: "[contenteditable=true]")
  end

  step :paste_link, ctx do
    ctx = UI.fill_rich_text(ctx, "")
    paste(ctx, false)
    ctx
  end

  step :paste_and_save_immediately, ctx do
    ctx = UI.fill_rich_text(ctx, "")
    paste(ctx, true)
    ctx |> UI.refute_has(testid: "submit")
  end

  step :assert_editor_title, ctx do
    ctx |> UI.assert_has(Wallaby.Query.css("[contenteditable=true] a[href='#{ctx.link_url}']", text: ctx.link_title))
  end

  step :assert_rendered_title, ctx do
    ctx |> UI.assert_has(Wallaby.Query.css("a[href='#{ctx.link_url}']", text: ctx.link_title))
  end

  step :follow_saved_link, ctx, destination_testid do
    selector = "a[href='#{ctx.link_url}']"
    Wallaby.Browser.execute_script(ctx.session, "document.querySelector(arguments[0]).target = '_self'", [selector])

    ctx
    |> UI.click(css: selector)
    |> UI.assert_location(ctx.link_path)
    |> UI.assert_has(testid: destination_testid)
  end

  step :save_document, ctx do
    ctx |> UI.click(testid: "submit") |> UI.refute_has(testid: "submit")
  end

  step :assert_persisted_url, ctx do
    saved = Repo.reload!(ctx.document).content
    [paragraph | _] = saved["content"]
    assert [%{"text" => title, "marks" => marks}] = paragraph["content"]
    assert title == ctx.link_url
    assert Enum.any?(marks, &(&1["type"] == "link" && &1["attrs"]["href"] == ctx.link_url))
    refute Jason.encode!(saved) =~ "operatelyResourceLink"
    ctx
  end

  defp link_to(ctx, path, title) do
    Map.merge(ctx, %{link_path: path, link_url: OperatelyWeb.Endpoint.url() <> path, link_title: title})
  end

  defp paste(ctx, save_immediately) do
    Wallaby.Browser.execute_script(
      ctx.session,
      """
        const editor = document.querySelector('[contenteditable=true]');
        editor.focus();
        const data = new DataTransfer();
        data.setData('text/plain', arguments[0]);
        editor.dispatchEvent(new ClipboardEvent('paste', {bubbles: true, cancelable: true, clipboardData: data}));
        if (arguments[1]) setTimeout(() => document.querySelector('[data-test-id=submit]').click(), 0);
      """,
      [ctx.link_url, save_immediately]
    )
  end
end
