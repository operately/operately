defmodule OperatelyWeb.Mcp.Tools.Tasks.UpdateNameTest do
  use Operately.DataCase, async: true

  alias Operately.Support.Factory
  alias OperatelyWeb.Mcp.Tools.Tasks.UpdateName
  alias OperatelyWeb.Mcp.ToolConnHelper
  alias OperatelyWeb.Paths

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_project(:project, :space)
    |> Factory.add_project_milestone(:milestone, :project)
    |> Factory.add_project_task(:task, :milestone)
  end

  test "call/2 renames a task", ctx do
    assert {:ok, %{task: task}} =
             UpdateName.call(ToolConnHelper.conn(ctx), %{
               "task_id" => Paths.task_id(ctx.task),
               "name" => "Renamed Project MCP Task"
             })

    assert task.name == "Renamed Project MCP Task"
    assert ToolConnHelper.reload(ctx.task).name == "Renamed Project MCP Task"
  end

  test "call/2 returns a field error for a blank name", ctx do
    assert {:error, :bad_request, _message, %{field: "name"}} =
             UpdateName.call(ToolConnHelper.conn(ctx), %{
               "task_id" => Paths.task_id(ctx.task),
               "name" => " "
             })
  end
end
