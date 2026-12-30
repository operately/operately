defmodule OperatelyWeb.Api.Projects.Get do
  @moduledoc """
  Retrieves a project by ID with optional includes for related data.
  """

  use Gettext, backend: OperatelyWeb.Gettext
  use TurboConnect.Query
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Projects.Project
  alias Operately.ResourceHubs.ResourceHub
  alias OperatelyWeb.Api.Serializer
  alias Operately.Notifications.UnreadNotificationsLoader

  inputs do
    field :id, :id, null: false

    field? :include_contributors, :boolean, null: true
    field? :include_goal, :boolean, null: true
    field? :include_last_check_in, :boolean, null: true
    field? :include_milestones, :boolean, null: true
    field? :include_permissions, :boolean, null: true
    field? :include_champion, :boolean, null: true
    field? :include_reviewer, :boolean, null: true
    field? :include_space, :boolean, null: true
    field? :include_resource_hub, :boolean, null: true
    field? :include_contributors_access_levels, :boolean, null: true
    field? :include_access_levels, :boolean, null: true
    field? :include_privacy, :boolean, null: true
    field? :include_retrospective, :boolean, null: true
    field? :include_potential_subscribers, :boolean, null: true
    field? :include_unread_notifications, :boolean, null: true
    field? :include_subscription_list, :boolean, null: true

    field? :include_markdown, :boolean
  end

  outputs do
    field :project, :project
    field? :markdown, :string
  end

  def call(conn, inputs) do
    with :ok <- check_inputs(inputs),
         {:ok, person} <- find_me(conn),
         {:ok, project} <- load(person, inputs.id, inputs, company_read_only(conn)) do
      serialize(project, inputs)
    end
  end

  defp serialize(project, inputs) do
    response_project = if inputs[:include_goal], do: project, else: %{project | goal: nil}
    json = Serializer.serialize(response_project, level: :full)

    if inputs[:include_markdown] do
      markdown = Operately.MD.Project.render(project)

      {:ok, %{project: json, markdown: markdown}}
    else
      {:ok, %{project: json}}
    end
  end

  def load(requester, id, inputs, company_read_only) do
    Project.get(requester,
      id: id,
      opts: [
        preload: preload(inputs),
        auth_preload: auth_preload(inputs),
        after_load: after_load(inputs, requester, company_read_only)
      ]
    )
  end

  def preload(inputs) do
    Inputs.parse_includes(inputs,
      always_include: :task_board,
      include_contributors: [contributors: [:person]],
      include_champion: [:champion],
      include_reviewer: [:reviewer],
      include_last_check_in: [last_check_in: :author],
      include_resource_hub: [resource_hub: :space],
      include_retrospective: [:retrospective],
      include_subscription_list: [subscription_list: [subscriptions: :person]]
    )
  end

  def auth_preload(inputs) do
    Inputs.parse_includes(inputs,
      include_goal: :goal,
      include_markdown: :goal,
      include_space: [:group]
    )
  end

  defp attach_project_to_hub(%Project{resource_hub: %ResourceHub{} = hub} = project) do
    # The outer project's optional includes don't apply to the hub's project reference.
    reference = Ecto.reset_fields(project, [:group, :privacy])
    %{project | resource_hub: %{hub | project: reference}}
  end

  defp attach_project_to_hub(project), do: project

  def after_load(inputs, person, company_read_only) do
    Inputs.parse_includes(inputs,
      include_resource_hub: &attach_project_to_hub/1,
      include_milestones: &Project.load_milestones/1,
      include_permissions: &Project.set_permissions(&1, company_read_only),
      include_contributors_access_levels: &Project.load_contributor_access_levels/1,
      include_access_levels: &Project.load_access_levels/1,
      include_privacy: &Project.load_privacy/1,
      include_potential_subscribers: &Project.load_potential_subscribers/1,
      include_unread_notifications: UnreadNotificationsLoader.load(person)
    )
  end

  defp check_inputs(inputs) do
    cond do
      inputs[:id] == nil ->
        {:error, :bad_request, gettext("id is required")}

      inputs[:include_contributors_access_levels] ->
        if inputs[:include_contributors] do
          :ok
        else
          {:error, :bad_request, gettext("include_contributors_access_levels requires include_contributors")}
        end

      true ->
        :ok
    end
  end
end
