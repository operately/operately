defmodule Operately.Operations.ProjectCreation do
  alias Operately.Repo
  alias Operately.Activities
  alias Operately.Access
  alias Operately.Companies
  alias Operately.Access.{Binding, Context}
  alias Operately.Operations.Notifications.Subscription, as: SubscriptionOps
  alias Operately.Operations.Notifications.SubscriptionList, as: SubscriptionListOps
  alias Operately.Notifications
  alias Operately.Notifications.Subscription
  alias Operately.Projects.{Project, Contributor}
  alias Operately.ResourceHubs.ResourceHub
  alias Operately.ContextualDates.ContextualDate
  alias Operately.Search.IndexUpdates
  alias Ecto.Multi

  defstruct [
    :company_id,
    :name,
    :champion_id,
    :reviewer_id,
    :creator_id,
    :creator_role,
    :visibility,
    :group_id,
    :goal_id,
    :description,
    :anonymous_access_level,
    :company_access_level,
    :space_access_level,
    :analytics_context,
    :timeframe
  ]

  def run(%__MODULE__{} = params) do
    build(params)
    |> Repo.transaction()
    |> extract_result()
  end

  def build(params) do
    Multi.new()
    |> insert_project(params)
    |> Operately.Tasks.TaskBoard.insert_for_project()
    |> insert_default_resource_hub()
    |> insert_access_context(params)
    |> insert_champion_as_contributor(params)
    |> insert_reviewer_as_contributor(params)
    |> insert_creator_as_contributor(params)
    |> insert_mentioned_people(params)
    |> insert_bindings(params)
    |> insert_activity(params)
    |> Companies.mark_setup_completed(params.company_id)
    |> track_workspace_activation(params)
    |> IndexUpdates.enqueue(:search_project, "project", fn changes -> changes.project.id end)
  end

  defp extract_result({:ok, %{project: project}}), do: {:ok, project}
  defp extract_result({:error, :project, %Ecto.Changeset{errors: [name: error]}, _changes}), do: {:error, {:invalid_name, error}}
  defp extract_result({:error, step, reason, _changes}), do: {:error, {step, reason}}

  defp track_workspace_activation(multi, params) do
    Operately.Analytics.enqueue_step(multi, :analytics_activation, fn %{project: project} ->
      creator = Repo.get!(Operately.People.Person, params.creator_id)
      Operately.Analytics.activate(params.company_id, creator.account_id, params.analytics_context || %{}, project.inserted_at)
    end)
  end

  defp insert_project(multi, params) do
    multi
    |> SubscriptionListOps.insert(%{subscription_parent_type: :project})
    |> Multi.insert(:project, fn changes ->
      Project.changeset(%{
        :company_id => params.company_id,
        :group_id => params.group_id,
        :goal_id => params.goal_id,
        :name => params.name,
        :description => params.description,
        :private => is_private(params.visibility),
        :creator_id => params.creator_id,
        :started_at => DateTime.utc_now(),
        :timeframe => params.timeframe || %{
          contextual_start_date: ContextualDate.create_day_date(Date.utc_today()),
          contextual_end_date: nil,
        },
        :next_check_in_scheduled_at => Operately.Time.first_friday_from_today(),
        :health => :on_track,
        :subscription_list_id => changes.subscription_list.id
      })
      |> Operately.Blobs.Attachments.track(%{id: params.creator_id, company_id: params.company_id})
    end)
    |> SubscriptionListOps.update(:project)
  end

  defp insert_default_resource_hub(multi) do
    Multi.insert(multi, :resource_hub, fn changes ->
      ResourceHub.changeset(%{
        project_id: changes.project.id,
        name: "Documents & Files",
      })
    end)
  end

  defp insert_mentioned_people(multi, params) do
    SubscriptionOps.insert(multi, %{id: params.creator_id}, %{
      content: params.description,
      subscriber_ids: []
    })
  end

  defp insert_access_context(multi, _params) do
    Multi.insert(multi, :context, fn changes ->
      Context.changeset(%{project_id: changes.project.id})
    end)
  end

  defp insert_champion_as_contributor(multi, params) do
    if params.champion_id do
      Multi.insert(multi, :champion, fn changes ->
        Contributor.changeset(%{
          project_id: changes.project.id,
          person_id: params.champion_id,
          responsibility: " ",
          role: :champion
        })
      end)
      |> Multi.run(:champion_subscription, fn _repo, %{project: project} ->
        ensure_subscription(project.subscription_list_id, params.champion_id)
      end)
    else
      multi
    end
  end

  defp insert_reviewer_as_contributor(multi, params) do
    if params.reviewer_id && params.reviewer_id != params.champion_id do
      Multi.insert(multi, :reviewer, fn changes ->
        Contributor.changeset(%{
          project_id: changes.project.id,
          person_id: params.reviewer_id,
          responsibility: " ",
          role: :reviewer
        })
      end)
      |> Multi.run(:reviewer_subscription, fn _repo, %{project: project} ->
        ensure_subscription(project.subscription_list_id, params.reviewer_id)
      end)
    else
      multi
    end
  end

  defp insert_creator_as_contributor(multi, params) do
    if creator_is_champion_or_reviewer?(params) do
      multi
    else
      Multi.insert(multi, :creator, fn changes ->
        Contributor.changeset(%{
          project_id: changes.project.id,
          person_id: params.creator_id,
          responsibility: params.creator_role,
          role: :contributor
        })
      end)
      |> Multi.run(:creator_subscription, fn _repo, %{project: project} ->
        ensure_subscription(project.subscription_list_id, params.creator_id)
      end)
    end
  end

  defp insert_bindings(multi, params) do
    full_access = Access.get_group!(company_id: params.company_id, tag: :full_access)
    standard = Access.get_group!(company_id: params.company_id, tag: :standard)
    space_full_access = Access.get_group!(group_id: params.group_id, tag: :full_access)
    space_standard = Access.get_group!(group_id: params.group_id, tag: :standard)

    multi
    |> Access.maybe_insert_anonymous_binding(params.company_id, params.anonymous_access_level)
    |> Access.insert_binding(:company_full_access_binding, full_access, Binding.full_access())
    |> Access.insert_binding(:company_members_binding, standard, params.company_access_level)
    |> Access.insert_binding(:space_full_access_binding, space_full_access, Binding.full_access())
    |> Access.insert_binding(:space_members_binding, space_standard, params.space_access_level)
    |> insert_binding_for_champion(params)
    |> insert_binding_for_reviewer(params)
    |> insert_binding_for_creator(params)
  end

  defp insert_binding_for_creator(multi, params) do
    if creator_is_champion_or_reviewer?(params) do
      multi
    else
      group = Access.get_group!(person_id: params.creator_id)
      Access.insert_binding(multi, :creator_binding, group, Binding.full_access())
    end
  end

  defp insert_binding_for_champion(multi, params) do
    if params.champion_id do
      group = Access.get_group!(person_id: params.champion_id)
      Access.insert_binding(multi, :champion_binding, group, Binding.full_access(), :champion)
    else
      multi
    end
  end

  defp insert_binding_for_reviewer(multi, params) do
    if params.reviewer_id && params.reviewer_id != params.champion_id do
      group = Access.get_group!(person_id: params.reviewer_id)
      Access.insert_binding(multi, :reviewer_binding, group, Binding.full_access(), :reviewer)
    else
      multi
    end
  end

  defp insert_activity(multi, params) do
    Activities.insert_sync(multi, params.creator_id, :project_created, fn changes ->
      %{
        company_id: changes.project.company_id,
        space_id: changes.project.group_id,
        project_id: changes.project.id,
        description: changes.project.description
      }
    end)
  end

  defp creator_is_champion_or_reviewer?(%__MODULE__{} = params) do
    params.champion_id == params.creator_id or params.reviewer_id == params.creator_id
  end

  defp is_private(visibility) do
    visibility != "everyone"
  end

  defp ensure_subscription(nil, _person_id), do: {:ok, nil}

  defp ensure_subscription(subscription_list_id, person_id) do
    case Subscription.get(:system, subscription_list_id: subscription_list_id, person_id: person_id) do
      {:error, :not_found} ->
        Notifications.create_subscription(%{
          subscription_list_id: subscription_list_id,
          person_id: person_id,
          type: :invited
        })

      {:ok, subscription} ->
        Notifications.update_subscription(subscription, %{canceled: false})
    end
  end
end
