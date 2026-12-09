defmodule OperatelyWeb.Api.RichContent.ResolveLinksTest do
  use OperatelyWeb.TurboCase

  alias Operately.Access.Binding

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_project(:project, :space, name: "Website")
    |> Factory.log_in_person(:creator)
  end

  test "resolves internal links and preserves destinations", ctx do
    path = Paths.project_path(ctx.company, ctx.project)
    url = OperatelyWeb.Endpoint.url() <> path <> "?tab=overview#comments"
    assert {200, %{links: links}} = query(ctx.conn, [:rich_content, :resolve_links], %{urls: [path, url, path, "https://example.com" <> path, "/bad"]})
    assert links == [%{url: path, title: "Website"}, %{url: url, title: "Website"}]
  end

  test "requires authentication", ctx do
    assert {401, _} = query(Phoenix.ConnTest.build_conn(), [:rich_content, :resolve_links], %{urls: [Paths.project_path(ctx.company, ctx.project)]})
  end

  test "names the selected section or task while preserving the complete URL", ctx do
    ctx =
      ctx
      |> Factory.add_resource_hub(:hub, :project, :creator)
      |> Factory.add_project_milestone(:milestone, :project)
      |> Factory.add_project_task(:task, :milestone, name: "Send launch brief")
      |> Factory.add_task_assignee(:assignee, :task, :creator)

    project = Paths.project_path(ctx.company, ctx.project)
    milestone = Paths.project_milestone_path(ctx.company, ctx.milestone)
    profile = Paths.profile_path(ctx.company, ctx.creator)
    task_id = Paths.task_id(ctx.task)

    assert_titles(ctx, [
      {project, "Website"},
      {project <> "?tab=unknown", "Website"},
      {project <> "?tab=overview&tab=tasks", "Website"},
      {project <> "?tab=tasks&milestone=#{Paths.milestone_id(ctx.milestone)}", "Website - Tasks"},
      {OperatelyWeb.Endpoint.url() <> project <> "?tab=docs-and-files#comments", "Website - Docs & Files"},
      {Paths.task_path(ctx.company, ctx.task), "Website - Send launch brief"},
      {project <> "?tab=tasks&taskId=#{task_id}", "Website - Send launch brief"},
      {milestone <> "?taskId=#{task_id}", "Website - Send launch brief"},
      {profile <> "?tab=tasks&taskId=#{task_id}", "Website - Send launch brief"}
    ])
  end

  test "uses the project title when its Docs & Files section is unavailable", ctx do
    ctx = Factory.add_resource_hub(ctx, :hub, :project, :creator)
    Repo.delete!(ctx.hub)

    assert_titles(ctx, [{Paths.project_path(ctx.company, ctx.project, tab: "docs-and-files"), "Website"}])
  end

  test "uses the owning board when naming a space task", ctx do
    ctx = ctx |> Factory.create_space_task(:task, :space, name: "Triage requests") |> Factory.add_space(:other_space)
    board = Repo.get!(Operately.Tasks.TaskBoard, ctx.task.board_id)
    board |> Ecto.Changeset.change(name: "Support") |> Repo.update!()
    task_url = Paths.space_task_path(ctx.company, ctx.space, ctx.task)
    direct_url = "/#{Paths.company_id(ctx.company)}/tasks/#{Paths.task_id(ctx.task)}"
    legacy_url = Paths.space_path(ctx.company, ctx.space) <> "/kanban?taskId=#{Paths.task_id(ctx.task)}"
    wrong_board_url = Paths.space_kanban_path(ctx.company, ctx.space, ctx.other_space.default_task_board_id) <> "?taskId=#{Paths.task_id(ctx.task)}"
    wrong_space_url = Paths.space_kanban_path(ctx.company, ctx.other_space, board.id) <> "?taskId=#{Paths.task_id(ctx.task)}"

    assert_titles(ctx, [
      {task_url, "Support - Triage requests"},
      {direct_url, "Support - Triage requests"},
      {legacy_url, "Support - Triage requests"},
      {wrong_board_url, nil},
      {wrong_space_url, nil}
    ])
  end

  test "uses template, task, and folder titles for their respective destinations", ctx do
    ctx =
      ctx
      |> Factory.add_project_template(:template, :space, name: "Launch template")
      |> Factory.add_project_template_milestone(:milestone, :template, title: "Release")
      |> Factory.add_project_template_task(:task, :template, milestone: :milestone, name: "Send launch brief")
      |> Factory.add_project_template_resource_folder(:folder, :template, name: "Briefs")
      |> Factory.add_project_template(:other_template, :space)

    template = Paths.project_template_path(ctx.company, ctx.template)
    other_template = Paths.project_template_path(ctx.company, ctx.other_template)
    milestone = template <> "/milestones/#{Paths.project_template_milestone_id(ctx.milestone)}"
    task_query = "?tab=tasks&taskId=#{Paths.project_template_task_id(ctx.task)}"
    folder_query = "?tab=docs-and-files&folderId=#{Operately.ShortUuid.encode!(ctx.folder.id)}"

    assert_titles(ctx, [
      {template, "Launch template"},
      {template <> "?tab=docs-and-files", "Launch template - Docs & Files"},
      {template <> task_query, "Launch template - Send launch brief"},
      {milestone <> task_query, "Launch template - Send launch brief"},
      {milestone, "Release"},
      {template <> folder_query, "Briefs"},
      {other_template <> task_query, nil},
      {other_template <> folder_query, nil}
    ])
  end

  test "uses the viewer's language for section titles and keeps user-authored names", ctx do
    ctx.creator |> Operately.People.Person.changeset(%{language: "fr"}) |> Repo.update!()
    ctx = Factory.log_in_person(ctx, :creator)
    project = Paths.project_path(ctx.company, ctx.project)
    assert_titles(ctx, [{project <> "?tab=tasks", "Website — Tâches"}])
  end

  test "labels space sections, goal sections, and non-default profile tabs", ctx do
    ctx = ctx |> Factory.add_goal(:goal, :space, name: "Improve onboarding") |> Factory.disable_space_tool(:space, :discussions)
    profile = Paths.profile_path(ctx.company, ctx.creator)

    assert_titles(ctx, [
      {Paths.space_work_map_path(ctx.company, ctx.space) <> "?tab=completed", ctx.space.name <> " - Work Map"},
      {Paths.space_discussions_path(ctx.company, ctx.space), ctx.space.name <> " - Discussions"},
      {Paths.goal_path(ctx.company, ctx.goal, tab: "check-ins"), "Improve onboarding - Check-ins"},
      {profile <> "?tab=tasks", ctx.creator.full_name},
      {profile <> "?tab=about", ctx.creator.full_name <> " - About"}
    ])
  end

  test "accepts exactly 100 URLs", ctx do
    projects = Enum.map(1..100, fn index -> Factory.add_project(ctx, :batch_project, :space, name: "Project #{index}").batch_project end)
    expected = Enum.map(projects, &%{url: Paths.project_path(ctx.company, &1), title: &1.name})
    assert {200, %{links: ^expected}} = query(ctx.conn, [:rich_content, :resolve_links], %{urls: Enum.map(expected, & &1.url)})
  end

  test "rejects oversized batches", ctx do
    assert {400, _} = query(ctx.conn, [:rich_content, :resolve_links], %{urls: List.duplicate("/bad", 101)})
  end

  test "accepts empty batches", ctx do
    assert {200, %{links: []}} = query(ctx.conn, [:rich_content, :resolve_links], %{urls: []})
  end

  test "requires the urls field", ctx do
    assert {400, _} = query(ctx.conn, [:rich_content, :resolve_links], %{})
  end

  test "rejects malformed lists and non-string entries", ctx do
    for urls <- ["not-a-list", %{"url" => "/bad"}, [%{"url" => "/bad"}]] do
      assert {400, _} = query(ctx.conn, [:rich_content, :resolve_links], %{urls: urls})
    end
  end

  test "returns titles with view-only company access", ctx do
    ctx =
      ctx
      |> Factory.add_project(:viewable, :space, company_access_level: Binding.view_access(), space_access_level: Binding.no_access())
      |> Factory.add_company_member(:viewer)
      |> Factory.log_in_person(:viewer)

    {:ok, project} = Operately.Projects.Project.get(ctx.viewer, id: ctx.viewable.id)
    assert project.request_info.access_level == Binding.view_access()
    url = Paths.project_path(ctx.company, project)
    assert {200, %{links: [%{url: ^url, title: "viewable"}]}} = query(ctx.conn, [:rich_content, :resolve_links], %{urls: [url]})
  end

  test "returns only accessible resources from a mixed batch", ctx do
    ctx =
      ctx
      |> Factory.add_project(:private, :space, company_access_level: Binding.no_access(), space_access_level: Binding.no_access())
      |> Factory.add_company_member(:viewer)
      |> Factory.log_in_person(:viewer)

    public_url = Paths.project_path(ctx.company, ctx.project)
    private_url = Paths.project_path(ctx.company, ctx.private, tab: "docs-and-files")

    assert {200, %{links: [%{url: ^public_url, title: "Website"}]}} =
             query(ctx.conn, [:rich_content, :resolve_links], %{urls: [private_url, public_url]})
  end

  test "child resources inherit project access granted through the space", ctx do
    ctx =
      ctx
      |> Factory.add_project(:project, :space, company_access_level: Binding.no_access(), space_access_level: Binding.view_access())
      |> add_project_resources()
      |> Factory.add_space_member(:viewer, :space, permissions: :view_access)
      |> Factory.add_company_member(:outsider)

    {:ok, project} = Operately.Projects.Project.get(ctx.viewer, id: ctx.project.id)
    assert project.request_info.access_level == Binding.view_access()
    expected = project_resource_links(ctx)
    urls = Enum.map(expected, & &1.url)
    viewer = Factory.log_in_person(ctx, :viewer)
    outsider = Factory.log_in_person(ctx, :outsider)

    assert {200, %{links: ^expected}} = query(viewer.conn, [:rich_content, :resolve_links], %{urls: urls})
    assert {200, %{links: []}} = query(outsider.conn, [:rich_content, :resolve_links], %{urls: urls})
  end

  test "space resource hubs restrict documents and files to space viewers", ctx do
    ctx =
      ctx
      |> Factory.add_space(:private_space, company_permissions: Binding.no_access())
      |> Factory.add_resource_hub(:hub, :private_space, :creator)
      |> Factory.add_document(:document, :hub)
      |> Factory.add_file(:file, :hub)
      |> Factory.add_space_member(:viewer, :private_space, permissions: :view_access)
      |> Factory.add_company_member(:outsider)

    expected = [
      %{url: Paths.document_path(ctx.company, ctx.document), title: ctx.document.name},
      %{url: Paths.file_path(ctx.company, ctx.file), title: ctx.file.name}
    ]

    urls = Enum.map(expected, & &1.url)
    viewer = Factory.log_in_person(ctx, :viewer)
    outsider = Factory.log_in_person(ctx, :outsider)

    assert {200, %{links: ^expected}} = query(viewer.conn, [:rich_content, :resolve_links], %{urls: urls})
    assert {200, %{links: []}} = query(outsider.conn, [:rich_content, :resolve_links], %{urls: urls})
  end

  test "omits other-company resources even when URLs use the current company prefix", ctx do
    other =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> add_project_resources()

    urls = Enum.map(project_resource_links(other), & &1.url)
    disguised_urls = Enum.map(project_resource_links(%{other | company: ctx.company}), & &1.url)
    assert {200, %{links: []}} = query(ctx.conn, [:rich_content, :resolve_links], %{urls: urls ++ disguised_urls})
  end

  test "stops resolving a resource after deletion for the same viewer", ctx do
    ctx = ctx |> Factory.add_company_member(:viewer) |> Factory.log_in_person(:viewer)
    url = Paths.project_path(ctx.company, ctx.project)
    assert {200, %{links: [%{url: ^url, title: "Website"}]}} = query(ctx.conn, [:rich_content, :resolve_links], %{urls: [url]})
    assert {:ok, _} = Operately.Projects.delete_project(ctx.project)
    assert {200, %{links: []}} = query(ctx.conn, [:rich_content, :resolve_links], %{urls: [url]})
  end

  test "only the author can resolve a draft discussion", ctx do
    ctx =
      ctx
      |> Factory.add_messages_board(:board, :space)
      |> Factory.add_draft_message(:draft, :board, title: "Unpublished")
      |> Factory.add_company_member(:viewer)

    url = Paths.message_path(ctx.company, ctx.draft)
    assert {200, %{links: [%{url: ^url, title: "Unpublished"}]}} = query(ctx.conn, [:rich_content, :resolve_links], %{urls: [url]})
    viewer = Factory.log_in_person(ctx, :viewer)
    assert {200, %{links: []}} = query(viewer.conn, [:rich_content, :resolve_links], %{urls: [url]})
  end

  defp add_project_resources(ctx) do
    ctx
    |> Factory.add_project_milestone(:milestone, :project)
    |> Factory.add_project_task(:task, :milestone)
    |> Factory.add_resource_hub(:hub, :project, :creator)
    |> Factory.add_document(:document, :hub)
    |> Factory.add_file(:file, :hub)
    |> Factory.add_folder(:folder, :hub)
    |> Factory.add_link(:link, :hub)
  end

  defp project_resource_links(ctx) do
    [
      %{url: Paths.project_path(ctx.company, ctx.project), title: ctx.project.name},
      %{url: Paths.project_milestone_path(ctx.company, ctx.milestone), title: ctx.milestone.title},
      %{url: Paths.task_path(ctx.company, ctx.task), title: ctx.project.name <> " - " <> ctx.task.name},
      %{url: Paths.document_path(ctx.company, ctx.document), title: ctx.document.name},
      %{url: Paths.file_path(ctx.company, ctx.file), title: ctx.file.name},
      %{url: Paths.folder_path(ctx.company, ctx.folder), title: ctx.folder.name},
      %{url: Paths.link_path(ctx.company, ctx.link), title: ctx.link.name}
    ]
  end

  defp assert_titles(ctx, expected) do
    urls = Enum.map(expected, &elem(&1, 0))
    links = for {url, title} <- expected, title != nil, do: %{url: url, title: title}
    assert {200, %{links: ^links}} = query(ctx.conn, [:rich_content, :resolve_links], %{urls: urls})
  end
end
