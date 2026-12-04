defmodule OperatelyWeb.Mcp.Tools.ProjectTemplates.CreateProjectTest do
  use Operately.DataCase, async: true

  alias Operately.Projects.Project
  alias Operately.ProjectTemplates.ProjectTemplate
  alias Operately.Support.Factory
  alias OperatelyWeb.Mcp.ToolConnHelper
  alias OperatelyWeb.Mcp.Tools.ProjectTemplates.CreateProject
  alias OperatelyWeb.Paths

  @created_schemas [
    Operately.Projects.Project,
    Operately.Projects.Milestone,
    Operately.Tasks.Task,
    Operately.ResourceHubs.ResourceHub,
    Operately.Activities.Activity,
    Operately.Notifications.SubscriptionList
  ]

  test "call/2 rejects an oversized project name" do
    ctx = setup_ctx()
    assert CreateProject.definition().input_schema["properties"]["name"]["maxLength"] == 255

    assert {:error, :bad_request, message} =
             CreateProject.call(ToolConnHelper.conn(ctx), Map.put(create_args(ctx), "name", String.duplicate("a", 256)))

    assert message =~ "255"
    assert Operately.Repo.aggregate(Project, :count) == 0
  end

  test "call/2 creates a project from a template" do
    ctx = setup_ctx()

    assert {:ok, %{project: project}} =
             CreateProject.call(ToolConnHelper.conn(ctx), create_args(ctx))

    db_project =
      project.id
      |> ToolConnHelper.decode_id!()
      |> then(&Operately.Repo.get!(Project, &1))

    assert db_project.name == "Materialized project"
    assert db_project.source_template_id == ctx.template.id
    assert db_project.group_id == ctx.space.id
    assert db_project.goal_id == nil
  end

  test "call/2 accepts an explicit null parent" do
    ctx = setup_ctx()

    assert {:ok, %{project: project}} =
             CreateProject.call(ToolConnHelper.conn(ctx), Map.put(create_args(ctx), "goal_id", nil))

    project_id = ToolConnHelper.decode_id!(project.id)
    assert Operately.Repo.get!(Project, project_id).goal_id == nil
  end

  test "call/2 decodes and forwards a visible parent goal" do
    ctx = setup_ctx() |> Factory.add_goal(:goal, :space)

    assert {:ok, %{project: project}} =
             CreateProject.call(ToolConnHelper.conn(ctx), Map.put(create_args(ctx), "goal_id", Paths.goal_id(ctx.goal)))

    project_id = ToolConnHelper.decode_id!(project.id)
    assert Operately.Repo.get!(Project, project_id).goal_id == ctx.goal.id
  end

  test "call/2 propagates rejection of an encoded foreign parent without writes" do
    ctx = setup_ctx() |> Factory.add_company_member(:actor)
    {:ok, _} = Operately.Groups.add_members(ctx.creator, ctx.space.id, [%{id: ctx.actor.id, access_level: Operately.Access.Binding.edit_access()}])
    foreign = %{} |> Factory.setup() |> Factory.add_space(:space) |> Factory.add_goal(:goal, :space)
    context = Operately.Access.get_context!(goal_id: foreign.goal.id)
    {:ok, _} = Operately.Access.bind_person(context, ctx.actor.id, Operately.Access.Binding.view_access())
    counts_before = created_counts()

    assert {:error, :not_found} =
             CreateProject.call(ToolConnHelper.conn_as(ctx, :actor), Map.put(create_args(ctx), "goal_id", Paths.goal_id(foreign.goal)))

    assert created_counts() == counts_before
  end

  test "call/2 returns forbidden for an archived template" do
    ctx = setup_ctx()

    archived =
      ctx.template
      |> ProjectTemplate.changeset(%{archived_at: DateTime.utc_now()})
      |> Operately.Repo.update!()

    assert {:error, :forbidden} =
             CreateProject.call(ToolConnHelper.conn(ctx), create_args(%{ctx | template: archived}))
  end

  defp setup_ctx do
    %{}
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_project_template(:template, :space, name: "Launch template", duration_days: 30)
  end

  defp create_args(ctx) do
    %{
      "template_id" => Paths.project_template_id(ctx.template),
      "space_id" => Paths.space_id(ctx.space),
      "start_date" => "2026-09-01",
      "name" => "Materialized project"
    }
  end

  defp created_counts, do: Enum.map(@created_schemas, &Operately.Repo.aggregate(&1, :count))
end
