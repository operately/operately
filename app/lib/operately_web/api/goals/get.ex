defmodule OperatelyWeb.Api.Goals.Get do
  @moduledoc """
  Retrieves a goal by ID with optional includes for related data.
  """

  use TurboConnect.Query
  use OperatelyWeb.Api.EndpointHelpers

  alias OperatelyWeb.Api.Serializer
  alias Operately.Goals.{CheckInTargets, Goal, Permissions}
  alias Operately.Notifications.UnreadNotificationsLoader

  inputs do
    field :id, :id

    field? :include_champion, :boolean, null: true
    field? :include_closed_by, :boolean, null: true
    field? :include_last_check_in, :boolean, null: true
    field? :include_permissions, :boolean, null: true
    field? :include_projects, :boolean, null: true
    field? :include_reviewer, :boolean, null: true
    field? :include_space, :boolean, null: true
    field? :include_space_members, :boolean, null: true
    field? :include_resource_hub, :boolean, null: true
    field? :include_access_levels, :boolean, null: true
    field? :include_privacy, :boolean, null: true
    field? :include_potential_subscribers, :boolean, null: true
    field? :include_unread_notifications, :boolean, null: true
    field? :include_retrospective, :boolean, null: true
    field? :include_checklist, :boolean
    field? :include_kpi_targets, :boolean, default: true
    field? :include_markdown, :boolean, default: false
  end

  outputs do
    field :goal, :goal, null: false
    field? :markdown, :string
  end

  def call(conn, %{id: _id} = inputs) do
    Action.new()
    |> run(:me, fn -> find_me(conn) end)
    |> run(:goal, fn ctx -> load(ctx, inputs, company_read_only(conn)) end)
    |> run(:check_permissions, fn ctx -> Permissions.check(ctx.goal.request_info.access_level, :can_view, company_read_only: company_read_only(conn)) end)
    |> run(:serialized, fn ctx -> serialize(ctx, inputs) end)
    |> respond()
  end

  defp serialize(ctx, inputs) do
    viewer = if inputs[:include_kpi_targets], do: ctx.me
    goal = CheckInTargets.load_last_check_in_visibility(ctx.goal, viewer)
    response_goal = if inputs[:include_projects], do: goal, else: %{goal | projects: nil}
    json = Serializer.serialize(response_goal, level: :full)

    if inputs.include_markdown do
      markdown = Operately.MD.Goal.render(goal, viewer)

      {:ok, %{goal: json, markdown: markdown}}
    else
      {:ok, %{goal: json}}
    end
  end

  defp respond(result) do
    case result do
      {:ok, ctx} -> {:ok, ctx.serialized}
      {:error, :id, _} -> {:error, :bad_request}
      {:error, :goal, _} -> {:error, :not_found}
      {:error, :check_permissions, _} -> {:error, :not_found}
      _ -> {:error, :not_found}
    end
  end

  defp load(ctx, inputs, company_read_only) do
    Goal.get(ctx.me,
      id: inputs.id,
      company_id: ctx.me.company_id,
      opts: [
        preload: preload(inputs, ctx.me),
        auth_preload: auth_preload(inputs),
        after_load: after_load(inputs, ctx.me, company_read_only)
      ]
    )
  end

  defp preload(inputs, person) do
    targets =
      if inputs[:include_kpi_targets] do
        Operately.Goals.targets_with_kpi_sources(person)
      else
        from t in Operately.Goals.targets_with_current_values(person), where: is_nil(t.baseline_period)
      end

    Inputs.parse_includes(inputs,
      include_champion: :champion,
      include_closed_by: :closed_by,
      include_reviewer: :reviewer,
      include_potential_subscribers: [:reviewer, :champion],
      include_last_check_in: [last_update: [:author, [reactions: :person]]],
      include_resource_hub: :resource_hub,
      include_checklist: [:checks],
      always_include: [targets: from(t in targets, order_by: [t.index, t.id])],
      always_include: [checks: from(c in Operately.Goals.Check, order_by: c.index)]
    )
  end

  defp auth_preload(inputs) do
    Inputs.parse_includes(inputs,
      include_potential_subscribers: [group: :members],
      include_space: [:group],
      include_space_members: [group: [:members, :company, :default_task_board]],
      include_markdown: :projects,
      include_projects: [projects: [:champion, :reviewer]],
      always_include: :parent_goal
    )
  end

  defp after_load(inputs, me, company_read_only) do
    Inputs.parse_includes(inputs,
      include_permissions: &Goal.preload_permissions(&1, nil, company_read_only),
      include_access_levels: &Goal.preload_access_levels/1,
      include_privacy: &Goal.load_privacy/1,
      include_potential_subscribers: &Goal.set_potential_subscribers/1,
      include_unread_notifications: UnreadNotificationsLoader.load(me),
      include_last_check_in: &Goal.load_last_check_in_permissions(&1, company_read_only),
      include_retrospective: &Goal.load_retrospective/1
    )
  end
end
