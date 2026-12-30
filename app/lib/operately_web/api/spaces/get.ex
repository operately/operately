defmodule OperatelyWeb.Api.Spaces.Get do
  @moduledoc """
  Retrieves a space by ID with optional related data.
  """

  use TurboConnect.Query
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Groups.{Group, Permissions}
  alias Operately.Notifications.UnreadNotificationsLoader

  inputs do
    field :id, :id, null: false
    field? :include_permissions, :boolean, null: true
    field? :include_members, :boolean, null: true
    field? :include_access_levels, :boolean, null: true
    field? :include_members_access_levels, :boolean, null: true
    field? :include_potential_subscribers, :boolean, null: true
    field? :include_unread_notifications, :boolean, null: true
    field? :include_markdown, :boolean, default: false
  end

  outputs do
    field :space, :space, null: false
    field? :markdown, :string
  end

  def call(conn, inputs) do
    Action.new()
    |> run(:me, fn -> find_me(conn) end)
    |> run(:space, fn ctx -> load(ctx, inputs, company_read_only(conn)) end)
    |> run(:check_permissions, fn ctx -> Permissions.check(ctx.space.request_info.access_level, :can_view, company_read_only: company_read_only(conn)) end)
    |> run(:board, fn ctx -> OperatelyWeb.Api.Tasks.BoardScope.resolve(ctx.me, ctx.space, nil) end)
    |> run(:serialized, fn ctx -> serialize(%{ctx.space | default_task_board: ctx.board}, inputs[:include_markdown]) end)
    |> respond()
  end

  defp serialize(space, include_md) do
    json = Serializer.serialize(space, level: :full)

    if include_md do
      markdown = Operately.MD.Space.render(space)

      {:ok, %{space: json, markdown: markdown}}
    else
      {:ok, %{space: json}}
    end
  end

  defp respond(result) do
    case result do
      {:ok, ctx} -> {:ok, ctx.serialized}
      {:error, :board, %{error: {:bad_request, message, details}}} -> {:error, :bad_request, message, details}
      {:error, :board, _} -> {:error, :bad_request}
      {:error, :update, _} -> {:error, :not_found}
      {:error, :check_permissions, _} -> {:error, :not_found}
      _ -> {:error, :not_found}
    end
  end

  defp load(ctx, inputs, company_read_only) do
    Group.get(ctx.me,
      id: inputs.id,
      company_id: ctx.me.company_id,
      opts: [
        preload: preload(inputs),
        after_load: after_load(ctx.me, inputs, company_read_only)
      ]
    )
  end

  defp preload(inputs) do
    Inputs.parse_includes(inputs,
      include_members: :members,
      include_potential_subscribers: :members,
      always_include: :company
    )
  end

  defp after_load(me, inputs, company_read_only) do
    Inputs.parse_includes(inputs,
      include_permissions: &Group.preload_permissions(&1, company_read_only),
      include_access_levels: &Group.preload_access_levels/1,
      include_members_access_levels: &Group.preload_members_access_level/1,
      include_potential_subscribers: &Group.set_potential_subscribers/1,
      include_unread_notifications: UnreadNotificationsLoader.load(me),
      always_include: preload_is_member(me),
      always_include: &sort_members/1
    )
  end

  defp preload_is_member(person) do
    fn space ->
      Group.load_is_member(space, person)
    end
  end

  defp sort_members(group) when is_list(group.members) do
    %{group | members: Enum.sort_by(group.members, & &1.full_name)}
  end

  defp sort_members(group), do: group
end
