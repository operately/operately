defmodule OperatelyWeb.Api.Companies.SearchTest do
  use OperatelyWeb.TurboCase

  alias Operately.Access
  alias Operately.Access.Binding
  alias Operately.Projects.Project
  alias Operately.Repo
  alias Operately.Search.SourceIndexer
  alias Operately.Support.{Factory, RichText}
  alias OperatelyWeb.Paths

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space, name: "Product Space")
  end

  test "requires authentication", ctx do
    assert {401, _} = query(ctx.conn, [:companies, :search], query: "customer evidence")
  end

  test "returns empty results for short, blank, malformed, and oversized queries", ctx do
    ctx = Factory.log_in_person(ctx, :creator)

    for search_query <- ["a", "   ", <<0, ?x>>, String.duplicate("query ", 101)] do
      assert {200, %{results: []}} =
               query(ctx.conn, [:companies, :search], query: search_query)
    end
  end

  test "project discussion search checks the project even when its space is visible", ctx do
    ctx =
      ctx
      |> Factory.add_space_member(:viewer, :space)
      |> Factory.add_goal(:goal, :space)
      |> Factory.add_project(:project, :space, goal: :goal, company_access_level: Binding.no_access(), space_access_level: Binding.no_access())
      |> Factory.add_project_discussion(:discussion, :project, message: "Migration evidence")
      |> Factory.log_in_person(:viewer)

    {:ok, _} = SourceIndexer.sync("discussion", ctx.discussion.id)
    assert {200, %{results: []}} = query(ctx.conn, [:companies, :search], query: "Migration evidence")

    context = Access.get_context!(project_id: ctx.project.id)
    assert {:ok, _} = Access.bind(context, person_id: ctx.viewer.id, level: Binding.view_access())

    assert {200, %{results: [result]}} = query(ctx.conn, [:companies, :search], query: "Migration evidence")
    assert result.type == "discussion"
    assert result.navigation_target.project_id == Operately.ShortUuid.encode!(ctx.project.id)
    assert result.navigation_target.goal_id == nil
    assert result.navigation_target.discussion_id == Operately.ShortUuid.encode!(ctx.discussion.id)
    assert result.url == Paths.to_url(Paths.project_discussion_path(ctx.company, ctx.discussion))

    assert {:ok, _} = Access.unbind(context, person_id: ctx.viewer.id)
    assert {200, %{results: []}} = query(ctx.conn, [:companies, :search], query: "Migration evidence")
  end

  test "goal discussion search checks the goal even when its space is visible", ctx do
    ctx =
      ctx
      |> Factory.add_space_member(:viewer, :space)
      |> Factory.add_goal(:goal, :space, company_access: Binding.no_access(), space_access: Binding.no_access())
      |> Factory.add_goal_discussion(:discussion, :goal, message: RichText.rich_text("Migration evidence"))
      |> Factory.log_in_person(:viewer)

    for state <- [:draft, :scheduled] do
      hidden = Operately.MessagesFixtures.message_fixture(ctx.creator.id, nil, goal_id: ctx.goal.id, state: state, title: "Migration evidence")
      {:ok, _} = SourceIndexer.sync("discussion", hidden.id)
    end

    {:ok, _} = SourceIndexer.sync("discussion", ctx.discussion.id)
    assert {200, %{results: []}} = query(ctx.conn, [:companies, :search], query: "Migration evidence")

    context = Access.get_context!(goal_id: ctx.goal.id)
    assert {:ok, _} = Access.bind(context, person_id: ctx.viewer.id, level: Binding.view_access())

    assert {200, %{results: [result]}} = query(ctx.conn, [:companies, :search], query: "Migration evidence")
    assert result.type == "discussion"
    assert result.navigation_target.goal_id == Operately.ShortUuid.encode!(ctx.goal.id)
    assert result.navigation_target.discussion_id == Operately.ShortUuid.encode!(ctx.discussion.id)
    assert result.url == Paths.to_url(Paths.goal_discussion_path(ctx.company, ctx.discussion))

    assert {:ok, _} = Access.unbind(context, person_id: ctx.viewer.id)
    assert {200, %{results: []}} = query(ctx.conn, [:companies, :search], query: "Migration evidence")
  end

  test "returns ordered title and body matches with full metadata", ctx do
    ctx =
      ctx
      |> Factory.add_project(:title_match, :space, name: "Signal roadmap")
      |> Factory.add_project(:body_match, :space, name: "Website redesign")
      |> update_project_description(:body_match, "Signal evidence from customer interviews")
      |> Factory.close_project(:body_match)
      |> index_project(:title_match)
      |> index_project(:body_match)
      |> Factory.log_in_person(:creator)

    assert {200, %{results: [title_match, body_match]}} =
             query(ctx.conn, [:companies, :search], query: "Signal")

    assert title_match.id == Operately.ShortUuid.encode!(ctx.title_match.id)
    assert title_match.type == "project"
    assert title_match.title == "Signal roadmap"
    assert title_match.context == "Product Space"
    assert title_match.matched_field == "name"
    assert title_match.snippet == nil
    assert title_match.state == nil
    assert is_binary(title_match.inserted_at)
    assert {:ok, _datetime, _} = DateTime.from_iso8601(title_match.inserted_at)

    assert title_match.navigation_target == %{
             resource_hub_id: nil,
             folder_id: nil,
             document_id: nil,
             file_id: nil,
             link_id: nil,
             space_id: nil,
             project_id: Operately.ShortUuid.encode!(ctx.title_match.id),
             goal_id: nil,
             milestone_id: nil,
             task_id: nil,
             board_id: nil,
             person_id: nil,
             discussion_id: nil,
             project_check_in_id: nil,
             goal_check_in_id: nil,
             project_retrospective_id: nil
           }

    assert body_match.id == Operately.ShortUuid.encode!(ctx.body_match.id)
    assert body_match.type == "project"
    assert body_match.title == "Website redesign"
    assert body_match.context == "Product Space"
    assert body_match.matched_field == "description"
    assert body_match.state == "closed"
    assert body_match.navigation_target.project_id == Operately.ShortUuid.encode!(ctx.body_match.id)
    assert body_match.snippet =~ "Signal evidence"
    refute body_match.snippet =~ "__OPERATELY_SEARCH"
  end

  test "applies live permission grants and revocations", ctx do
    ctx =
      ctx
      |> Factory.add_company_member(:viewer)
      |> Factory.add_project(:private_project, :space,
        name: "Private project",
        company_access_level: Binding.no_access(),
        space_access_level: Binding.no_access()
      )
      |> update_project_description(:private_project, "Confidential acquisition marker")
      |> index_project(:private_project)
      |> Factory.log_in_person(:viewer)

    assert {200, %{results: []}} =
             query(ctx.conn, [:companies, :search], query: "Confidential acquisition marker")

    context = Access.get_context!(project_id: ctx.private_project.id)
    assert {:ok, _binding} = Access.bind(context, person_id: ctx.viewer.id, level: Binding.view_access())

    assert {200, %{results: [%{id: result_id}]}} =
             query(ctx.conn, [:companies, :search], query: "Confidential acquisition marker")

    assert result_id == Operately.ShortUuid.encode!(ctx.private_project.id)
    assert {:ok, _binding} = Access.unbind(context, person_id: ctx.viewer.id)

    assert {200, %{results: []}} =
             query(ctx.conn, [:companies, :search], query: "Confidential acquisition marker")
  end

  test "serializes milestone, task, and person search results", ctx do
    ctx =
      ctx
      |> Factory.add_project(:project, :space, name: "Expansion program")
      |> Factory.add_project_milestone(:milestone, :project, title: "Launch marker")
      |> Factory.add_project_task(:task, :milestone, name: "Interview marker")
      |> Factory.add_company_member(:teammate, name: "Taylor Marker", title: "Product strategist")

    assert {:ok, _} = SourceIndexer.sync("milestone", ctx.milestone.id)
    assert {:ok, _} = SourceIndexer.sync("task", ctx.task.id)
    assert {:ok, _} = SourceIndexer.sync("person", ctx.teammate.id)
    ctx = Factory.log_in_person(ctx, :creator)

    assert {200, %{results: [%{type: "milestone", matched_field: "title", navigation_target: milestone_target}]}} =
             query(ctx.conn, [:companies, :search], query: "Launch marker")

    assert milestone_target.milestone_id == Operately.ShortUuid.encode!(ctx.milestone.id)

    assert {200, %{results: [%{type: "task", matched_field: "name", navigation_target: task_target} = task_result]}} =
             query(ctx.conn, [:companies, :search], query: "Interview marker")

    assert task_target.task_id == Operately.ShortUuid.encode!(ctx.task.id)
    assert task_target.project_id == Operately.ShortUuid.encode!(ctx.project.id)
    assert task_target.space_id == Operately.ShortUuid.encode!(ctx.space.id)
    assert task_result.url == Paths.to_url(Paths.project_task_path(ctx.company, ctx.task))

    assert {200, %{results: [%{type: "person", matched_field: "title", navigation_target: person_target}]}} =
             query(ctx.conn, [:companies, :search], query: "Product strategist")

    assert person_target.person_id == Operately.ShortUuid.encode!(ctx.teammate.id)
  end

  test "returns the owning board URL for non-default board tasks", ctx do
    board = Repo.insert!(%Operately.Tasks.TaskBoard{space_id: ctx.space.id, name: "Support", task_statuses: Repo.get!(Operately.Tasks.TaskBoard, ctx.space.default_task_board_id).task_statuses})

    ctx =
      ctx
      |> Factory.create_space_task(:space_task, :space, name: "Space task marker", board_id: board.id)
      |> Factory.log_in_person(:creator)

    assert {:ok, _} = SourceIndexer.sync("task", ctx.space_task.id)

    assert {200, %{results: [result]}} =
             query(ctx.conn, [:companies, :search], query: "Space task marker")

    assert result.url == Paths.to_url(Paths.space_task_path(ctx.company, ctx.space, ctx.space_task))

    assert result.navigation_target.space_id == Operately.ShortUuid.encode!(ctx.space.id)
    assert result.navigation_target.project_id == nil
    assert result.navigation_target.board_id == Operately.ShortUuid.encode!(board.id)
  end

  test "applies optional space, type, time, and sort filters", ctx do
    ctx =
      ctx
      |> Factory.add_space(:marketing, name: "Marketing Space")
      |> Factory.add_project(:product_project, :space, name: "Filter marker product")
      |> Factory.add_project(:marketing_project, :marketing, name: "Filter marker marketing")
      |> Factory.add_goal(:product_goal, :space, name: "Filter marker goal")
      |> update_project_description(:product_project, "Filter marker shared body")
      |> update_project_description(:marketing_project, "Filter marker shared body")
      |> update_goal_description(:product_goal, "Filter marker shared body")
      |> index_project(:product_project)
      |> index_project(:marketing_project)
      |> index_goal(:product_goal)
      |> Factory.log_in_person(:creator)

    space_id = Paths.space_id(ctx.space)

    assert {200, %{results: results}} =
             query(ctx.conn, [:companies, :search],
               query: "Filter marker",
               space_ids: [space_id],
               types: ["project"]
             )

    assert Enum.map(results, & &1.id) == [Operately.ShortUuid.encode!(ctx.product_project.id)]

    set_entry_inserted_at(ctx.marketing_project, days_ago(1))
    set_entry_inserted_at(ctx.product_project, days_ago(5))
    set_entry_inserted_at(ctx.product_goal, days_ago(40))

    assert {200, %{results: recent_results}} =
             query(ctx.conn, [:companies, :search],
               query: "Filter marker",
               time_range: "last_7_days",
               sort: "most_recent"
             )

    assert Enum.map(recent_results, & &1.id) == [
             Operately.ShortUuid.encode!(ctx.marketing_project.id),
             Operately.ShortUuid.encode!(ctx.product_project.id)
           ]
  end

  defp update_project_description(ctx, project_name, description) do
    project =
      ctx
      |> Map.fetch!(project_name)
      |> Project.changeset(%{description: RichText.rich_text(description)})
      |> Operately.Blobs.Attachments.track(nil)
      |> Repo.update!()

    Map.put(ctx, project_name, project)
  end

  defp update_goal_description(ctx, goal_name, description) do
    goal =
      ctx
      |> Map.fetch!(goal_name)
      |> Operately.Goals.Goal.changeset(%{description: RichText.rich_text(description)})
      |> Operately.Blobs.Attachments.track(nil)
      |> Repo.update!()

    Map.put(ctx, goal_name, goal)
  end

  defp index_project(ctx, project_name) do
    project = Map.fetch!(ctx, project_name)
    assert {:ok, _summary} = SourceIndexer.sync("project", project.id)
    ctx
  end

  defp index_goal(ctx, goal_name) do
    goal = Map.fetch!(ctx, goal_name)
    assert {:ok, _summary} = SourceIndexer.sync("goal", goal.id)
    ctx
  end

  defp set_entry_inserted_at(resource, inserted_at) do
    import Ecto.Query

    source_type =
      case resource do
        %Project{} -> :project
        %Operately.Goals.Goal{} -> :goal
      end

    from(entry in Operately.Search.Entry,
      where: entry.source_type == ^source_type and entry.source_id == ^resource.id
    )
    |> Repo.update_all(set: [source_inserted_at: inserted_at])
  end

  defp days_ago(days) do
    DateTime.utc_now()
    |> DateTime.shift(day: -days)
    |> DateTime.to_naive()
    |> NaiveDateTime.truncate(:microsecond)
  end
end
