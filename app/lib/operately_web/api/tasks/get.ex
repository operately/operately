defmodule OperatelyWeb.Api.Tasks.Get do
  @moduledoc """
  Retrieves a task by ID with optional related data.
  """

  use TurboConnect.Query
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Tasks.Task
  alias Operately.Projects.Permissions

  inputs do
    field :id, :id, null: false
    field? :include_assignees, :boolean, null: false
    field? :include_milestone, :boolean, null: false
    field? :include_project, :boolean, null: false
    field? :include_creator, :boolean, null: false
    field? :include_project_space, :boolean, null: false
    field? :include_permissions, :boolean, null: false
    field? :include_subscription_list, :boolean, null: false
    field? :include_available_statuses, :boolean, null: false
    field? :include_markdown, :boolean, default: false
  end

  outputs do
    field? :task, :task, null: true
    field? :markdown, :string
  end

  def call(conn, inputs) do
    with {:ok, task} <- load(me(conn), inputs, company_read_only(conn)),
         {:ok, :allowed} <- Permissions.check(task.request_info.access_level, :can_view, company_read_only: company_read_only(conn)) do
      serialize(task, inputs[:include_markdown])
    else
      {:error, :forbidden} -> {:error, :forbidden}
      {:error, _} -> {:error, :not_found}
    end
  end

  defp serialize(task, include_md) do
    json = Serializer.serialize(task, level: :full)

    if include_md do
      markdown = Operately.MD.Task.render(task)

      {:ok, %{task: json, markdown: markdown}}
    else
      {:ok, %{task: json}}
    end
  end

  defp load(person, inputs, company_read_only) do
    Task.get(person, id: inputs.id, opts: [
      preload: preload(inputs),
      auth_preload: auth_preload(inputs),
      after_load: after_load(inputs, company_read_only)
    ])
  end

  defp preload(inputs) do
    Inputs.parse_includes(inputs,
      include_assignees: [:assigned_people],
      include_milestone: [milestone: :project],
      include_project: [:project],
      include_creator: [:creator],
      include_subscription_list: [subscription_list: [subscriptions: :person]]
    )
  end

  defp auth_preload(inputs) do
    Inputs.parse_includes(inputs,
      include_project_space: [:project_space]
    )
  end

  defp after_load(inputs, company_read_only) do
    Inputs.parse_includes(inputs,
      include_permissions: &Task.set_permissions(&1, company_read_only),
      include_available_statuses: &Task.preload_available_statuses/1
    )
  end
end
