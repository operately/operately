defmodule OperatelyWeb.Api.ProjectTemplates.CreateProjectTest do
  use OperatelyWeb.TurboCase

  alias Operately.Access.Binding
  alias Operately.ProjectTemplates.ProjectTemplate
  alias Operately.Repo

  @created_schemas [
    Operately.Projects.Project,
    Operately.Projects.Milestone,
    Operately.Tasks.Task,
    Operately.ResourceHubs.ResourceHub,
    Operately.Activities.Activity,
    Operately.Notifications.SubscriptionList
  ]

  @permissions_table [
    %{permissions: :view_access, expected: 403},
    %{permissions: :comment_access, expected: 403},
    %{permissions: :edit_access, expected: 200},
    %{permissions: :full_access, expected: 200}
  ]

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_project_template(:template, :space, duration_days: 10)
    |> Factory.add_project_template_milestone(:milestone, :template, due_offset_days: 5)
    |> Factory.add_project_template_task(:task, :template, milestone: :milestone, due_offset_days: 3)
    |> Factory.log_in_person(:creator)
  end

  test "requires authentication", _ctx do
    assert {401, _} = mutation(Phoenix.ConnTest.build_conn(), [:project_templates, :create_project], %{})
  end

  test "creates an independent project from an active template", ctx do
    assert {200, response} = request(ctx)
    {:ok, project_id} = OperatelyWeb.Api.Helpers.decode_id(response.project.id)
    project = Repo.get!(Operately.Projects.Project, project_id) |> Repo.preload([:milestones, :tasks])

    assert project.source_template_id == ctx.template.id
    assert project.group_id == ctx.space.id
    assert Operately.ContextualDates.Timeframe.start_date(project.timeframe) == ~D[2028-01-10]
    assert Operately.ContextualDates.Timeframe.end_date(project.timeframe) == ~D[2028-01-20]
    assert length(project.milestones) == 1
    assert length(project.tasks) == 1
    assert project.goal_id == nil
  end

  describe "parent goal authorization" do
    setup ctx do
      ctx = Factory.add_company_member(ctx, :actor)
      {:ok, _} = Operately.Groups.add_members(ctx.creator, ctx.space.id, [%{id: ctx.actor.id, access_level: Binding.edit_access()}])

      ctx
      |> Factory.log_in_person(:actor)
      |> Factory.add_api_token(:write_token, :actor, read_only: false)
    end

    for parent <- [:inaccessible, :foreign, :missing] do
      @parent parent

      test "rejects #{@parent} parent before materialization through both APIs", ctx do
        goal_id = parent_goal_id(ctx, @parent)
        counts_before = created_counts()

        assert {404, _} = request(ctx, goal_id: Paths.goal_id(goal_id))
        assert created_counts() == counts_before

        assert {404, _} =
                 external_mutation(external_conn(), ctx.write_token, "project_templates/create_project", request_inputs(ctx, goal_id: Paths.goal_id(goal_id)))

        assert created_counts() == counts_before
      end
    end

    test "accepts a visible same-company parent", ctx do
      ctx = Factory.add_goal(ctx, :visible_goal, :space, company_access: Binding.view_access(), space_access: Binding.no_access())

      assert {200, response} = request(ctx, goal_id: Paths.goal_id(ctx.visible_goal))
      {:ok, project_id} = OperatelyWeb.Api.Helpers.decode_id(response.project.id)
      project = Repo.get!(Operately.Projects.Project, project_id) |> Repo.preload([:milestones, :tasks])

      assert project.goal_id == ctx.visible_goal.id
      assert length(project.milestones) == 1
      assert length(project.tasks) == 1
    end

    test "accepts an omitted parent", ctx do
      assert {200, response} = request(ctx)
      {:ok, project_id} = OperatelyWeb.Api.Helpers.decode_id(response.project.id)
      assert Repo.get!(Operately.Projects.Project, project_id).goal_id == nil
    end

    test "accepts an explicit nil parent", ctx do
      assert {200, response} = request(ctx, goal_id: nil)
      {:ok, project_id} = OperatelyWeb.Api.Helpers.decode_id(response.project.id)
      assert Repo.get!(Operately.Projects.Project, project_id).goal_id == nil
    end
  end

  test "requires a start date", ctx do
    assert {400, _} = request(ctx, start_date: nil)
  end

  test "rejects an oversized project name without creating project records", ctx do
    schemas = [Operately.Projects.Project, Operately.Activities.Activity, Operately.Notifications.SubscriptionList]
    counts_before = Enum.map(schemas, &Repo.aggregate(&1, :count))

    assert {400, response} = request(ctx, name: String.duplicate("a", 256))
    assert response.message =~ "255"
    assert Enum.map(schemas, &Repo.aggregate(&1, :count)) == counts_before
  end

  test "rejects archived templates", ctx do
    template = ctx.template |> ProjectTemplate.changeset(%{archived_at: DateTime.utc_now()}) |> Repo.update!()
    assert {403, _} = request(%{ctx | template: template})
  end

  test "does not disclose templates from another Space", ctx do
    ctx = ctx |> Factory.add_space(:other_space) |> Factory.add_project_template(:other_template, :other_space)
    assert {404, _} = request(ctx, template_id: Paths.project_template_id(ctx.other_template))
  end

  tabletest @permissions_table do
    test "returns #{@test.expected} for #{@test.permissions} Space access", ctx do
      ctx = ctx |> Factory.add_space_member(:person, :space, permissions: @test.permissions) |> Factory.log_in_person(:person)

      assert {code, _response} = request(ctx)
      assert code == @test.expected
    end
  end

  test "rejects creation in company read-only mode", ctx do
    %{company_id: ctx.company.id, access_state: :read_only}
    |> Operately.Billing.CompanyBillingAccount.changeset()
    |> Repo.insert!()

    assert {403, _} = request(ctx)
  end

  defp request(ctx, attrs \\ []) do
    mutation(ctx.conn, [:project_templates, :create_project], request_inputs(ctx, attrs))
  end

  defp request_inputs(ctx, attrs) do
    defaults = %{
      space_id: Paths.space_id(ctx.space),
      template_id: Paths.project_template_id(ctx.template),
      start_date: "2028-01-10",
      name: "Generated project",
      anonymous_access_level: Binding.no_access(),
      company_access_level: Binding.view_access(),
      space_access_level: Binding.edit_access()
    }

    Enum.into(attrs, defaults)
  end

  defp parent_goal_id(ctx, :inaccessible) do
    ctx
    |> Factory.add_goal(:private_goal, :space, company_access: Binding.no_access(), space_access: Binding.no_access())
    |> Map.fetch!(:private_goal)
    |> Map.fetch!(:id)
  end

  defp parent_goal_id(ctx, :foreign) do
    foreign = %{} |> Factory.setup() |> Factory.add_space(:space) |> Factory.add_goal(:goal, :space)
    context = Operately.Access.get_context!(goal_id: foreign.goal.id)
    {:ok, _} = Operately.Access.bind_person(context, ctx.actor.id, Binding.view_access())
    foreign.goal.id
  end

  defp parent_goal_id(_ctx, :missing), do: Ecto.UUID.generate()

  defp created_counts, do: Enum.map(@created_schemas, &Repo.aggregate(&1, :count))

  defp external_conn do
    Phoenix.ConnTest.build_conn()
    |> Plug.Conn.put_req_header("content-type", "application/json")
  end
end
