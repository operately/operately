defmodule OperatelyWeb.MarkdownExportControllerTest do
  use OperatelyWeb.ConnCase

  import Operately.GoalsFixtures
  import Operately.GroupsFixtures
  import Operately.KpisFixtures
  import Operately.PeopleFixtures
  import Operately.ProjectsFixtures

  alias Operately.Access.Binding
  alias Operately.Support.Factory
  alias OperatelyWeb.Paths

  setup :register_and_log_in_account

  test "private exports reject removed members and either inactive membership field", ctx do
    space = group_fixture(ctx.person, company_id: ctx.company.id)
    goal = goal_fixture(ctx.person, company_id: ctx.company.id, space_id: space.id)
    project = project_fixture(%{company_id: ctx.company.id, creator_id: ctx.person.id, group_id: space.id})
    conn = delete_req_header(ctx.conn, "x-company-id")
    paths = [Paths.export_goal_markdown_path(ctx.company, goal), Paths.export_project_markdown_path(ctx.company, project)]
    for path <- paths, do: assert(get(conn, path).status == 200)

    ctx.account |> Ecto.Changeset.change(first_login_at: DateTime.utc_now() |> DateTime.truncate(:second)) |> Operately.Repo.update!()
    assert {:ok, removed} = Operately.Operations.CompanyMemberRemoving.run(ctx.company_creator, ctx.person)

    for attrs <- [
          %{suspended: removed.suspended, suspended_at: removed.suspended_at},
          %{suspended: true, suspended_at: nil},
          %{suspended: false, suspended_at: DateTime.utc_now() |> DateTime.truncate(:second)}
        ] do
      ctx.person |> Operately.Repo.reload!() |> Ecto.Changeset.change(attrs) |> Operately.Repo.update!()
      assert Map.take(Operately.Repo.reload!(ctx.person), [:suspended, :suspended_at]) == attrs

      for path <- paths do
        response = get(conn, path)
        assert response.status == 404
        assert response.resp_body == ""
      end
    end
  end

  test "export resolves the URL company language and reflects language preference changes", ctx do
    {:ok, _} = Operately.People.update_person(ctx.person, %{language: "pt-BR"})
    space = group_fixture(ctx.person, company_id: ctx.company.id, name: "Literal Space")
    goal = goal_fixture(ctx.person, %{company_id: ctx.company.id, space_id: space.id, name: "Literal Goal <hello>"})
    conn = delete_req_header(ctx.conn, "x-company-id")
    response = get(conn, Paths.export_goal_markdown_path(ctx.company, goal))
    assert response.status == 200
    assert response.resp_body =~ "# Literal Goal <hello>"
    assert response.resp_body =~ "Espaço: Literal Space"
    assert response.resp_body =~ "## Descrição"

    Operately.People.update_person(ctx.person, %{language: "en"})
    response = get(conn, Paths.export_goal_markdown_path(ctx.company, goal))
    assert response.resp_body =~ "Space: Literal Space"
    assert response.resp_body =~ "## Description"
  end

  test "project export includes the resources required by the markdown renderer", ctx do
    space = group_fixture(ctx.person, company_id: ctx.company.id, name: "Growth")
    goal = goal_fixture(ctx.person, %{company_id: ctx.company.id, space_id: space.id, name: "Increase Revenue"})

    project =
      project_fixture(%{
        company_id: ctx.company.id,
        creator_id: ctx.person.id,
        group_id: space.id,
        goal_id: goal.id,
        name: "Paid Acquisition"
      })

    milestone_fixture(%{project_id: project.id, creator_id: ctx.person.id, title: "Landing Page"})
    check_in_fixture(%{project_id: project.id, author_id: ctx.person.id})

    contributor = person_fixture(company_id: ctx.company.id, full_name: "Jordan Contributor")

    {:ok, _} =
      Operately.Projects.create_contributor(contributor, %{
        person_id: contributor.id,
        responsibility: "Growth Engineer",
        project_id: project.id,
        permissions: Binding.edit_access()
      })

    conn = get(ctx.conn, Paths.export_project_markdown_path(ctx.company, project))

    assert conn.status == 200
    assert get_resp_header(conn, "content-type") == ["text/markdown"]
    assert conn.resp_body =~ "Space: #{space.name}"
    assert conn.resp_body =~ "Parent Goal: #{goal.name}"
    assert conn.resp_body =~ "## Contributors"
    assert conn.resp_body =~ contributor.full_name
    assert conn.resp_body =~ "## Milestones"
    assert conn.resp_body =~ "## Check-ins"
  end

  test "goal export includes the resources required by the markdown renderer", ctx do
    space = group_fixture(ctx.person, company_id: ctx.company.id, name: "Growth")
    reviewer = person_fixture(company_id: ctx.company.id, full_name: "Robin Reviewer", title: "VP Sales")

    goal =
      goal_fixture(ctx.person,
        company_id: ctx.company.id,
        space_id: space.id,
        name: "Increase Revenue",
        champion_id: ctx.person.id,
        reviewer_id: reviewer.id
      )

    project_fixture(%{
      company_id: ctx.company.id,
      creator_id: ctx.person.id,
      group_id: space.id,
      goal_id: goal.id,
      name: "Funnel Optimization"
    })

    goal_update_fixture(ctx.person, goal)

    conn = get(ctx.conn, Paths.export_goal_markdown_path(ctx.company, goal))

    assert conn.status == 200
    assert get_resp_header(conn, "content-type") == ["text/markdown"]
    assert conn.resp_body =~ "Space: #{space.name}"
    assert conn.resp_body =~ "Champion: #{ctx.person.full_name}"
    assert conn.resp_body =~ "Reviewer: #{reviewer.full_name}"
    assert conn.resp_body =~ "## Related Projects"
    assert conn.resp_body =~ "Funnel Optimization"
    assert conn.resp_body =~ "## Check-ins"
  end

  test "project and goal downloads only show readable parent goals", ctx do
    ctx =
      ctx
      |> Map.put(:creator, ctx.company_creator)
      |> Factory.add_space(:space)
      |> Factory.add_goal(:private, :space, name: "Restricted parent", company_access: Binding.no_access(), space_access: Binding.no_access())
      |> Factory.add_goal(:child, :space, parent_goal: :private)
      |> Factory.add_project(:project, :space, goal: :private)

    owner = Operately.Repo.preload(ctx.company_creator, :account)
    owner_conn = log_in_account(build_conn(), owner.account, ctx.company)

    for path <- [Paths.export_project_markdown_path(ctx.company, ctx.project), Paths.export_goal_markdown_path(ctx.company, ctx.child)] do
      markdown = download_markdown(ctx.conn, path)
      refute markdown =~ ctx.private.name
      refute markdown =~ "Parent Goal:"
      assert download_markdown(owner_conn, path) =~ ctx.private.name
    end
  end

  test "goal downloads include private projects only for viewers with access", ctx do
    ctx =
      ctx
      |> Map.put(:creator, ctx.company_creator)
      |> Factory.add_space(:space)
      |> Factory.add_goal(:goal, :space)
      |> Factory.add_project(:visible, :space, goal: :goal)
      |> Factory.add_project(:private, :space, goal: :goal, company_access_level: Binding.no_access(), space_access_level: Binding.no_access())

    path = Paths.export_goal_markdown_path(ctx.company, ctx.goal)
    markdown = download_markdown(ctx.conn, path)
    assert markdown =~ ctx.visible.name
    refute markdown =~ ctx.private.name
    refute markdown =~ ctx.private.id

    owner = Operately.Repo.preload(ctx.company_creator, :account)
    owner_markdown = download_markdown(log_in_account(build_conn(), owner.account, ctx.company), path)
    assert owner_markdown =~ ctx.private.name
    assert owner_markdown =~ ctx.private.id
  end

  test "goal downloads include live and saved readings only with the rollout and source access", ctx do
    private_space = group_fixture(ctx.company_creator, company_permissions: Binding.no_access())
    kpi = kpi_fixture(ctx.company_creator, space_id: private_space.id)
    entry = kpi_entry_fixture(ctx.company_creator, kpi, period: ~D[2026-10-01], value: 120)
    goal = goal_fixture(ctx.person, space_id: ctx.company.company_space_id)
    target = goal_target_fixture(goal, name: "Measured adoption", kpi_id: kpi.id, baseline_period: entry.period)
    goal_update_fixture(ctx.person, goal)
    kpi_entry_fixture(ctx.company_creator, kpi, period: ~D[2026-11-01], value: 135)

    path = Paths.export_goal_markdown_path(ctx.company, goal)
    owner = Operately.Repo.preload(ctx.company_creator, :account)
    owner_conn = log_in_account(build_conn(), owner.account, ctx.company)
    refute download_markdown(owner_conn, path) =~ target.name

    {:ok, _} = Operately.Companies.enable_experimental_feature(ctx.company, "work_map_v2")
    markdown = download_markdown(owner_conn, path)
    assert markdown =~ "Current Value: 135.0 users"
    assert markdown =~ "#{target.name} - 120 users"
    refute download_markdown(ctx.conn, path) =~ target.name
  end

  defp download_markdown(conn, path), do: conn |> get(path) |> response(200)
end
