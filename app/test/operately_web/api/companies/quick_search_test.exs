defmodule OperatelyWeb.Api.Companies.QuickSearchTest do
  use OperatelyWeb.TurboCase

  import Mock

  alias Operately.Access
  alias Operately.Access.Binding
  alias Operately.Repo
  alias Operately.Support.{Factory, RichText}

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space, name: "Searchable Space")
    |> Factory.create_space_task(:space_task, :space, name: "Searchable Space Task")
    |> Factory.add_messages_board(:board, :space)
    |> Factory.add_message(:discussion, :board, title: "Searchable Discussion")
    |> Factory.add_resource_hub(:hub, :space, :creator)
    |> Factory.add_document(:document, :hub, name: "Searchable Document")
  end

  test "requires authentication", ctx do
    assert {401, _} = query(ctx.conn, [:companies, :quick_search], query: "Searchable")
  end

  test "returns all eleven non-null groups", ctx do
    ctx = Factory.log_in_person(ctx, :creator)

    assert {200, result} = query(ctx.conn, [:companies, :quick_search], query: "Searchable")

    assert Enum.map(result.spaces, & &1.id) == [Paths.space_id(ctx.space)]

    assert [%{id: task_id, name: "Searchable Space Task", url: task_url}] = result.tasks
    assert task_id == Paths.task_id(ctx.space_task)
    assert task_url == Paths.to_url(Paths.space_task_path(ctx.company, ctx.space, ctx.space_task))

    assert result.discussions == [
             %{
               __typename: "quick_search_discussion",
               id: Paths.message_id(ctx.discussion),
               title: "Searchable Discussion",
               context: "Searchable Space",
               project_id: nil,
               goal_id: nil,
               url: Paths.to_url(Paths.message_path(ctx.company, ctx.discussion))
             }
           ]

    assert result.documents == [
             %{
               id: Paths.document_id(ctx.document),
               name: "Searchable Document",
               context: "Searchable Space",
               url: Paths.to_url(Paths.document_path(ctx.company, ctx.document))
             }
           ]

    assert Map.keys(result) |> Enum.sort() ==
             ~w(discussions documents files folders goals links milestones people projects spaces tasks)a
  end

  test "includes completed work only when requested", ctx do
    ctx =
      ctx
      |> Factory.add_project(:project, :space, name: "Completed Project")
      |> Factory.add_goal(:goal, :space, name: "Completed Goal")
      |> Factory.add_project_milestone(:milestone, :project, title: "Completed Milestone")
      |> Factory.add_project_task(:project_task, :milestone, name: "Completed Project Task")
      |> Factory.create_space_task(:completed_space_task, :space, name: "Completed Space Task")

    {:ok, _} = Operately.Tasks.update_task(ctx.completed_space_task, %{task_status: completed_status()})
    ctx = ctx |> Factory.close_project(:project) |> Factory.close_goal(:goal) |> Factory.log_in_person(:creator)

    assert {200, defaults} = query(ctx.conn, [:companies, :quick_search], query: "Completed")
    assert defaults.projects == []
    assert defaults.goals == []
    assert defaults.tasks == []

    assert {200, false_results} = query(ctx.conn, [:companies, :quick_search], query: "Completed", include_completed: false)
    assert false_results == defaults

    assert {200, completed} = query(ctx.conn, [:companies, :quick_search], query: "Completed", include_completed: true)
    assert Enum.map(completed.projects, & &1.id) == [Paths.project_id(ctx.project)]
    assert Enum.map(completed.goals, & &1.id) == [Paths.goal_id(ctx.goal)]
    assert Enum.map(completed.tasks, & &1.id) |> Enum.sort() == Enum.sort([Paths.task_id(ctx.project_task), Paths.task_id(ctx.completed_space_task)])
    assert completed.milestones == []
  end

  test "returns the complete empty response for short and invalid queries", ctx do
    ctx = Factory.log_in_person(ctx, :creator)

    expected = %{
      spaces: [],
      projects: [],
      goals: [],
      milestones: [],
      tasks: [],
      people: [],
      discussions: [],
      folders: [],
      documents: [],
      files: [],
      links: []
    }

    assert {200, ^expected} = query(ctx.conn, [:companies, :quick_search], query: "a")
    assert {200, ^expected} = query(ctx.conn, [:companies, :quick_search], query: <<0, ?x>>)
  end

  test "does not return body-only matches or body fields", ctx do
    ctx.discussion
    |> Ecto.Changeset.change(body: RichText.rich_text("Body-only marker"))
    |> Repo.update!()

    ctx.document
    |> Ecto.Changeset.change(content: RichText.rich_text("Body-only marker"))
    |> Repo.update!()

    ctx = Factory.log_in_person(ctx, :creator)

    assert {200, result} = query(ctx.conn, [:companies, :quick_search], query: "Searchable")
    refute Map.has_key?(hd(result.discussions), :body)
    refute Map.has_key?(hd(result.documents), :content)

    assert {200, body_results} =
             query(ctx.conn, [:companies, :quick_search], query: "Body-only marker")

    assert body_results.discussions == []
    assert body_results.documents == []
  end

  test "quick search links only published project discussions the reader can access", ctx do
    ctx =
      ctx
      |> Factory.add_space_member(:viewer, :space)
      |> Factory.add_project(:project, :space, company_access_level: Binding.no_access(), space_access_level: Binding.no_access())
      |> Factory.add_project_discussion(:published, :project, title: "Discussion marker")
      |> Factory.log_in_person(:viewer)

    Operately.MessagesFixtures.message_fixture(ctx.creator.id, nil, project_id: ctx.project.id, state: :draft, title: "Discussion marker draft")
    assert {200, %{discussions: []}} = query(ctx.conn, [:companies, :quick_search], query: "Discussion marker")

    context = Access.get_context!(project_id: ctx.project.id)
    assert {:ok, _} = Access.bind(context, person_id: ctx.viewer.id, level: Binding.view_access())

    assert {200, %{discussions: [result]}} = query(ctx.conn, [:companies, :quick_search], query: "Discussion marker")

    assert result == %{
             __typename: "quick_search_discussion",
             id: Paths.message_id(ctx.published),
             title: ctx.published.title,
             context: ctx.project.name,
             goal_id: nil,
             project_id: Paths.project_id(ctx.project.id),
             url: Paths.to_url(Paths.project_discussion_path(ctx.company, ctx.published))
           }
  end

  test "quick search links only published goal discussions the reader can access", ctx do
    ctx =
      ctx
      |> Factory.add_space_member(:viewer, :space)
      |> Factory.add_goal(:goal, :space, company_access: Binding.no_access(), space_access: Binding.no_access())
      |> Factory.add_goal_discussion(:published, :goal, title: "Discussion marker")
      |> Factory.log_in_person(:viewer)

    Operately.MessagesFixtures.message_fixture(ctx.creator.id, nil, goal_id: ctx.goal.id, state: :draft, title: "Discussion marker draft")
    assert {200, %{discussions: []}} = query(ctx.conn, [:companies, :quick_search], query: "Discussion marker")

    context = Access.get_context!(goal_id: ctx.goal.id)
    assert {:ok, _} = Access.bind(context, person_id: ctx.viewer.id, level: Binding.view_access())

    assert {200, %{discussions: [result]}} = query(ctx.conn, [:companies, :quick_search], query: "Discussion marker")

    assert result == %{
             project_id: nil,
             __typename: "quick_search_discussion",
             id: Paths.message_id(ctx.published),
             title: ctx.published.title,
             context: ctx.goal.name,
             goal_id: Paths.goal_id(ctx.goal.id),
             url: Paths.to_url(Paths.goal_discussion_path(ctx.company, ctx.published))
           }
  end

  test "applies live space permissions to discussions and resource hub items", ctx do
    ctx =
      ctx
      |> Factory.add_company_member(:viewer)
      |> Factory.add_space(:private_space, name: "Private Space", company_permissions: Binding.no_access())
      |> Factory.add_messages_board(:private_board, :private_space)
      |> Factory.add_message(:private_discussion, :private_board, title: "Permission Marker")
      |> Factory.add_resource_hub(:private_hub, :private_space, :creator)
      |> Factory.add_document(:private_document, :private_hub, name: "Permission Marker")
      |> Factory.log_in_person(:viewer)

    assert {200, result} = query(ctx.conn, [:companies, :quick_search], query: "Permission Marker")
    assert result.discussions == []
    assert result.documents == []

    context = Access.get_context!(group_id: ctx.private_space.id)
    assert {:ok, _binding} = Access.bind(context, person_id: ctx.viewer.id, level: Binding.view_access())

    assert {200, result} = query(ctx.conn, [:companies, :quick_search], query: "Permission Marker")
    assert Enum.map(result.discussions, & &1.id) == [Paths.message_id(ctx.private_discussion)]
    assert Enum.map(result.documents, & &1.id) == [Paths.document_id(ctx.private_document)]

    assert {:ok, _binding} = Access.unbind(context, person_id: ctx.viewer.id)

    assert {200, result} = query(ctx.conn, [:companies, :quick_search], query: "Permission Marker")
    assert result.discussions == []
    assert result.documents == []
  end

  test "does not return resources from another company", ctx do
    _other =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:other_space, name: "Other Space")
      |> Factory.add_messages_board(:other_board, :other_space)
      |> Factory.add_message(:other_discussion, :other_board, title: "Company Isolation Marker")
      |> Factory.add_resource_hub(:other_hub, :other_space, :creator)
      |> Factory.add_document(:other_document, :other_hub, name: "Company Isolation Marker")

    ctx = Factory.log_in_person(ctx, :creator)

    assert {200, result} = query(ctx.conn, [:companies, :quick_search], query: "Company Isolation Marker")
    assert result.discussions == []
    assert result.documents == []
  end

  @tag :parallel_failure
  test "parallel queue failure reaches the HTTP error handler", ctx do
    ctx = ctx |> Factory.setup() |> Factory.log_in_person(:creator)
    owner = self()
    error = %DBConnection.ConnectionError{reason: :queue_timeout, message: "private diagnostic"}

    with_mock Operately.Repo, [:passthrough],
      all: fn query ->
        if self() == owner, do: :meck.passthrough([query]), else: raise(error)
      end do
      ExUnit.CaptureLog.capture_log(fn ->
        {503, _, body} =
          Phoenix.ConnTest.assert_error_sent(503, fn ->
            Phoenix.ConnTest.dispatch(ctx.conn, OperatelyWeb.Endpoint, :get, "/api/v2/companies/quick_search", %{query: "test"})
          end)

        assert Jason.decode!(body)["code"] == "database_connection_queue_timeout"
      end)
    end
  end

  @tag :parallel_failure
  test "parallel unrelated failure reaches the HTTP error handler", ctx do
    ctx = ctx |> Factory.setup() |> Factory.log_in_person(:creator)
    owner = self()
    error = %RuntimeError{message: "private diagnostic"}

    with_mock Operately.Repo, [:passthrough],
      all: fn query ->
        if self() == owner, do: :meck.passthrough([query]), else: raise(error)
      end do
      ExUnit.CaptureLog.capture_log(fn ->
        conn = Phoenix.ConnTest.dispatch(ctx.conn, OperatelyWeb.Endpoint, :get, "/api/v2/companies/quick_search", %{query: "test"})
        assert conn.status == 500
        refute Map.has_key?(Jason.decode!(conn.resp_body), "code")
      end)
    end
  end

  defp completed_status do
    %{id: Ecto.UUID.generate(), label: "Done", color: :green, index: 2, value: "done", closed: true}
  end
end
