defmodule OperatelyWeb.Mcp.Tools.Projects.UpdateContributorTest do
  use Operately.DataCase, async: true

  alias Operately.Support.Factory
  alias Operately.Access.Binding
  alias Operately.Projects.Contributor
  alias Operately.Repo
  alias OperatelyWeb.Mcp.ToolConnHelper
  alias OperatelyWeb.Mcp.Tools.Projects.UpdateContributor
  alias OperatelyWeb.Paths

  test "call/2 updates a project contributor" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_contributor(:contributor, :project)

    assert {:ok, %{contributor: contributor}} =
             UpdateContributor.call(ToolConnHelper.conn(ctx), %{
               "contributor_id" => Paths.project_contributor_id(ctx.contributor),
               "responsibility" => "Updated responsibility",
               "access_level" => "comment_access",
               "role" => "reviewer"
             })

    assert contributor.id == Paths.project_contributor_id(ctx.contributor)
    assert contributor.responsibility == "Updated responsibility"
    assert contributor.role == "reviewer"

    reloaded = ToolConnHelper.reload(ctx.contributor)
    assert reloaded.responsibility == "Updated responsibility"
    assert reloaded.role == :reviewer
  end

  test "omitted and null access levels cannot replace a champion for an editor" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space, company_permissions: Binding.no_access())
      |> Factory.add_project(:project, :space,
        visibility: "invite-only",
        company_access_level: Binding.no_access(),
        space_access_level: Binding.no_access()
      )
      |> Factory.add_project_contributor(:editor, :project)

    editor = Repo.preload(ctx.editor, :person).person
    champion = Repo.get_by!(Contributor, project_id: ctx.project.id, role: :champion)
    editor_account = Repo.preload(editor, :account).account
    conn = ToolConnHelper.conn_with_assigns(editor_account, ctx.company, editor, ["mcp:write"])
    inputs = %{"contributor_id" => Paths.project_contributor_id(champion), "person_id" => Paths.person_id(editor)}

    assert {:error, :forbidden} = UpdateContributor.call(conn, inputs)
    assert {:error, :forbidden} = UpdateContributor.call(conn, Map.put(inputs, "access_level", nil))
    assert Repo.reload(champion).role == :champion
    assert Repo.reload(ctx.editor).role == :contributor
  end
end
