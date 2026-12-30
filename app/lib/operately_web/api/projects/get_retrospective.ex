defmodule OperatelyWeb.Api.Projects.GetRetrospective do
  @moduledoc """
  Retrieves a project retrospective.
  """

  use TurboConnect.Query
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Projects.{Permissions, Retrospective}
  alias Operately.Notifications.UnreadNotificationsLoader

  inputs do
    field :project_id, :id, null: false
    field? :include_author, :boolean, null: true
    field? :include_project, :boolean, null: true
    field? :include_closed_at, :boolean, null: true
    field? :include_permissions, :boolean, null: true
    field? :include_reactions, :boolean, null: true
    field? :include_subscriptions_list, :boolean, null: true
    field? :include_potential_subscribers, :boolean, null: true
    field? :include_unread_notifications, :boolean, null: true
  end

  outputs do
    field :retrospective, :project_retrospective, null: false
  end

  def call(conn, inputs) do
    Action.new()
    |> run(:me, fn -> find_me(conn) end)
    |> run(:retrospective, fn ctx -> load(ctx, inputs, company_read_only(conn)) end)
    |> run(:check_permissions, fn ctx -> Permissions.check(ctx.retrospective.request_info.access_level, :can_view, company_read_only: company_read_only(conn)) end)
    |> run(:serialized, fn ctx -> {:ok, %{retrospective: Serializer.serialize(ctx.retrospective)}} end)
    |> respond()
   end

  defp respond(result) do
    case result do
      {:ok, ctx} -> {:ok, ctx.serialized}
      {:error, :id, _} -> {:error, :bad_request}
      {:error, :message, _} -> {:error, :not_found}
      {:error, :check_permissions, _} -> {:error, :not_found}
      _ -> {:error, :not_found}
    end
  end

  defp load(ctx, inputs, company_read_only) do
    Retrospective.get(ctx.me, project_id: inputs.project_id, opts: [
      preload: preload(inputs),
      after_load: after_load(inputs, ctx.me, company_read_only),
    ])
  end

  def preload(inputs) do
    Inputs.parse_includes(inputs, [
      include_author: [:author],
      include_project: [project: [:champion, :reviewer]],
      include_closed_at: [:project],
      include_reactions: [reactions: :person],
      include_subscriptions_list: :subscription_list,
      always_include: [:acknowledged_by],
    ])
  end

  def after_load(inputs, person, company_read_only) do
    Inputs.parse_includes(inputs, [
      include_permissions: &Retrospective.set_permissions(&1, company_read_only),
      include_potential_subscribers: &Retrospective.load_potential_subscribers/1,
      include_unread_notifications: UnreadNotificationsLoader.load(person),
    ])
  end
end
