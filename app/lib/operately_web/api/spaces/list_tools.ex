defmodule OperatelyWeb.Api.Spaces.ListTools do
  @moduledoc """
  Lists all tools and their contents for a space.
  Set discussion_preview to true to return only the seven latest published discussions per board.
  """

  use TurboConnect.Query
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Goals.Goal
  alias Operately.Projects.Project
  alias Operately.Messages.{MessagesBoard, Message}
  alias Operately.ResourceHubs.{ResourceHub, Node}
  alias Operately.Groups.Group
  alias Operately.Groups.SpaceTools
  alias OperatelyWeb.Api.ProjectTemplates.List, as: ProjectTemplateList
  alias Operately.Access.Filters
  alias Operately.Kpis

  @discussion_preview_size 7

  inputs do
    field :space_id, :id, null: false
    field? :discussion_preview, :boolean, default: false, null: false
  end

  outputs do
    field :tools, :space_tools, null: false
  end

  def call(conn, inputs) do
    Action.new()
    |> run(:me, fn -> find_me(conn) end)
    |> run(:space, fn -> load_space(inputs.space_id) end)
    |> run(:tools_data, fn ctx -> load_tools_data(ctx.space, ctx.me, inputs[:discussion_preview]) end)
    |> run(:serialized, fn ctx -> serialize(ctx) end)
    |> respond()
  end

  defp respond(result) do
    case result do
      {:ok, ctx} -> {:ok, ctx.serialized}
      {:error, :space, _} -> {:error, :not_found}
      {:error, :nodes, _} -> {:error, :not_found}
      {:error, :bad_request, message} -> {:error, :bad_request, message}
      _ -> {:error, :internal_server_error}
    end
  end

  defp serialize(ctx) do
    space_tools = SpaceTools.build_struct(ctx.space.tools, ctx.tools_data)

    {:ok, %{tools: Serializer.serialize(space_tools)}}
  end

  defp load_space(space_id) do
    case Repo.get(Group, space_id) do
      nil -> {:error, :not_found}
      space -> {:ok, space}
    end
  end

  defp load_tools_data(space, me, discussion_preview) do
    [{:ok, projects}, {:ok, goals}, {:ok, tasks}, {:ok, messages_boards}, {:ok, resource_hubs}, {:ok, kpis}, {:ok, templates}] =
      Operately.Parallel.run([
        fn -> load_projects(space.id, me) end,
        fn -> load_goals(space.id, me) end,
        fn -> if space.tools.tasks_enabled, do: load_tasks(space.id, me), else: {:ok, []} end,
        fn -> if space.tools.discussions_enabled, do: load_messages_boards(space.id, me, discussion_preview), else: {:ok, []} end,
        fn -> if space.tools.resource_hub_enabled, do: load_resource_hubs(space.id, me), else: {:ok, []} end,
        fn -> if space.tools.kpis_enabled, do: load_kpis(space.id, me), else: {:ok, []} end,
        fn -> if space.tools.templates_enabled, do: load_templates(space, me), else: {:ok, []} end
      ])

    {:ok,
     %{
       projects: projects,
       goals: goals,
       tasks: tasks,
       task_boards: OperatelyWeb.Api.Tasks.BoardScope.list(me, space),
       messages_boards: messages_boards,
       resource_hubs: resource_hubs,
       kpis: kpis,
       templates: templates
     }}
  end

  defp load_projects(space_id, me) do
    projects =
      from(p in Project,
        as: :project,
        preload: [last_check_in: :author, milestones: :project],
        where: p.status != "paused"
      )
      |> Project.scope_space(space_id)
      |> Filters.filter_by_view_access(me.id)
      |> Project.order_by_name()
      |> Repo.all()

    {:ok, projects}
  end

  defp load_goals(space_id, me) do
    visible_parents = from(g in Goal, as: :goal) |> Filters.filter_by_view_access(me.id)

    goals =
      from(g in Goal, as: :goals, preload: [:last_update, :checks, parent_goal: ^visible_parents, targets: ^Operately.Goals.targets_with_current_values(me)])
      |> Goal.scope_space(space_id)
      |> Filters.filter_by_view_access(me.id)
      |> Repo.all()
      |> Operately.Goals.CheckInTargets.load_last_check_in_visibility(me)

    {:ok, goals}
  end

  defp load_tasks(space_id, me) do
    tasks =
      from(t in Operately.Tasks.Task,
        join: s in assoc(t, :space), as: :space,
        preload: [:assigned_people]
      )
      |> Operately.Tasks.Task.scope_space(space_id)
      |> Filters.filter_by_view_access(me.id, named_binding: :space)
      |> Repo.all()

    {:ok, tasks}
  end

  defp load_messages_boards(space_id, me, discussion_preview) do
    messages = from(m in Message, where: m.state == :published, order_by: [desc: m.published_at, desc: m.id])
    messages = if discussion_preview, do: limit_per_board(messages, space_id), else: messages

    boards =
      from(b in MessagesBoard, join: s in assoc(b, :space), as: :space, preload: [messages: ^messages], where: b.space_id == ^space_id)
      |> Filters.filter_by_view_access(me.id, named_binding: :space)
      |> Repo.all()
      |> Repo.preload(messages: :author)
      |> MessagesBoard.load_messages_comments_count()

    {:ok, boards}
  end

  defp limit_per_board(messages, space_id) do
    recent =
      from(m in messages,
        where: m.messages_board_id == parent_as(:board).id,
        limit: @discussion_preview_size,
        select: %{id: m.id}
      )

    ids =
      from(b in MessagesBoard,
        as: :board,
        where: b.space_id == ^space_id,
        inner_lateral_join: m in subquery(recent),
        on: true,
        select: m.id
      )

    from(m in messages, where: m.id in subquery(ids))
  end

  defp load_resource_hubs(space_id, me) do
    nodes_q = from(n in Node, where: is_nil(n.parent_folder_id)) |> Node.preload_content()

    hubs =
      from(h in ResourceHub,
        left_join: space in assoc(h, :space), as: :space,
        preload: [nodes: ^nodes_q],
        where: h.space_id == ^space_id,
        order_by: [asc: h.position, asc: h.inserted_at, asc: h.id]
      )
      |> Filters.filter_by_view_access(me.id, named_binding: :space)
      |> Repo.all()
      |> ResourceHub.set_children_count()
      |> ResourceHub.load_comments_count()

    {:ok, hubs}
  end

  defp load_kpis(space_id, me) do
    kpis =
      Kpis.Kpi.list(me, space_id: space_id, opts: [preload: [:champion], order_by: [asc: :name]])
      |> Kpis.load_recent_entries()

    {:ok, kpis}
  end

  defp load_templates(space, me) do
    {:ok, ProjectTemplateList.list_accessible(me, %{space_id: space.id, archive_status: :active})}
  end
end
