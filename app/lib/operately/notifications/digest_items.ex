defmodule Operately.Notifications.DigestItems do
  import Ecto.Query

  alias Operately.Goals.Goal
  alias Operately.Projects.{CheckIn, Project}
  alias Operately.Repo
  alias Operately.Updates.{Comment, Reaction}
  alias OperatelyEmail.Emails.{GoalCheckInCommentedEmail, ProjectCheckInCommentedEmail, ProjectCheckInSubmittedEmail, ReactionReceivedEmail}

  require Logger

  def build(notifications, person) do
    activities = Enum.map(notifications, & &1.activity)

    resources = %{
      reactions: load_reaction_resources(activities),
      project_check_ins: load_project_check_in_resources(activities),
      project_check_in_comments: load_project_check_in_comment_resources(activities),
      goal_check_in_comments: load_goal_check_in_comment_resources(activities)
    }

    {digest_items, included_notifications} =
      Enum.reduce(notifications, {[], []}, fn notification, {items, included} ->
        activity = notification.activity

        case buffered_item(person, activity, resources) do
          {:ok, item} ->
            {[item | items], [notification | included]}

          :skip ->
            {items, included}
        end
      end)

    {Enum.reverse(digest_items), Enum.reverse(included_notifications)}
  end

  defp load_reaction_resources(activities) do
    activities =
      activities
      |> Enum.filter(&(&1.action == "reaction_received"))
      |> Enum.map(&Operately.Activities.cast_content/1)

    target_ids = activities |> Enum.map(& &1.content.target_id) |> Enum.uniq()
    reactor_ids = activities |> Enum.flat_map(& &1.content.reactor_ids) |> Enum.uniq()

    %{
      activities: Repo.preload(activities, :author) |> Map.new(&{&1.id, &1}),
      by_target: load_reactions(target_ids, reactor_ids)
    }
  end

  defp load_reactions([], _reactor_ids), do: %{}

  defp load_reactions(target_ids, reactor_ids) do
    from(r in Reaction,
      where: r.entity_id in ^target_ids and r.person_id in ^reactor_ids,
      order_by: r.inserted_at,
      select: map(r, [:entity_type, :entity_id, :person_id, :emoji])
    )
    |> Repo.all()
    |> Enum.group_by(&{&1.entity_type, &1.entity_id})
  end

  defp load_project_check_in_resources(activities) do
    activities = Enum.filter(activities, &(&1.action == "project_check_in_submitted"))

    case activities do
      [] ->
        nil

      _ ->
        project_ids = activities |> Enum.map(& &1.content["project_id"]) |> Enum.uniq()
        check_in_ids = activities |> Enum.map(& &1.content["check_in_id"]) |> Enum.uniq()

        projects = Repo.all(from(p in Project, where: p.id in ^project_ids)) |> Map.new(&{&1.id, &1})
        check_ins = Repo.all(from(c in CheckIn, where: c.id in ^check_in_ids)) |> Map.new(&{&1.id, &1})
        activities = Repo.preload(activities, author: :company) |> Map.new(&{&1.id, &1})

        %{projects: projects, check_ins: check_ins, activities: activities}
    end
  end

  defp load_goal_check_in_comment_resources(activities) do
    activities = Enum.filter(activities, &(&1.action == "goal_check_in_commented"))
    comment_ids = activities |> Enum.map(& &1.content["comment_id"]) |> Enum.uniq()
    comments = load_resources_by_id(Comment, comment_ids)

    activities = Enum.filter(activities, &Map.has_key?(comments, &1.content["comment_id"]))
    goal_ids = activities |> Enum.map(& &1.content["goal_id"]) |> Enum.uniq()
    goals = load_resources_by_id(Goal, goal_ids)
    activities = Repo.preload(activities, author: :company) |> Map.new(&{&1.id, &1})

    %{comments: comments, goals: goals, activities: activities}
  end

  defp load_project_check_in_comment_resources(activities) do
    activities = Enum.filter(activities, &(&1.action == "project_check_in_commented"))
    comments = load_resources_by_id(Comment, activity_resource_ids(activities, "comment_id"))

    activities = Enum.filter(activities, &Map.has_key?(comments, &1.content["comment_id"]))
    projects = load_resources_by_id(Project, activity_resource_ids(activities, "project_id"))
    check_ins = load_resources_by_id(CheckIn, activity_resource_ids(activities, "check_in_id"))
    activities = Repo.preload(activities, author: :company) |> Map.new(&{&1.id, &1})

    %{comments: comments, projects: projects, check_ins: check_ins, activities: activities}
  end

  defp activity_resource_ids(activities, key) do
    activities
    |> Enum.map(& &1.content[key])
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
  end

  defp load_resources_by_id(_schema, []), do: %{}

  defp load_resources_by_id(schema, ids) do
    Repo.all(from(resource in schema, where: resource.id in ^ids)) |> Map.new(&{&1.id, &1})
  end

  defp buffered_item(person, %{action: "reaction_received"} = activity, %{reactions: resources}) do
    activity = Map.fetch!(resources.activities, activity.id)
    target = {activity.content.target_type, activity.content.target_id}
    reactions = Map.get(resources.by_target, target, [])

    case ReactionReceivedEmail.buffered_item(person, activity, reactions) do
      :skip -> :skip
      item -> {:ok, item}
    end
  end

  defp buffered_item(person, %{action: "project_check_in_submitted", content: %{"project_id" => project_id, "check_in_id" => check_in_id}} = activity, %{
         project_check_ins: resources
       })
       when is_binary(project_id) and is_binary(check_in_id) do
    activity = Map.fetch!(resources.activities, activity.id)
    project = fetch_resource!(resources.projects, project_id, Project)
    check_in = fetch_resource!(resources.check_ins, check_in_id, CheckIn)

    {:ok, ProjectCheckInSubmittedEmail.buffered_item(person, activity, {project, check_in})}
  end

  defp buffered_item(person, %{action: "project_check_in_commented"} = activity, %{project_check_in_comments: resources}) do
    with {:ok, comment} <- Map.fetch(resources.comments, activity.content["comment_id"]),
         project_id when not is_nil(project_id) <- activity.content["project_id"],
         project = fetch_resource!(resources.projects, project_id, Project),
         check_in_id when not is_nil(check_in_id) <- activity.content["check_in_id"] do
      check_in = fetch_resource!(resources.check_ins, check_in_id, CheckIn)
      activity = Map.fetch!(resources.activities, activity.id)

      {:ok, ProjectCheckInCommentedEmail.buffered_item(person, activity, {project, check_in, comment})}
    else
      :error -> :skip
      nil -> :skip
    end
  end

  defp buffered_item(person, %{action: "goal_check_in_commented"} = activity, %{goal_check_in_comments: resources}) do
    case Map.fetch(resources.comments, activity.content["comment_id"]) do
      :error ->
        :skip

      {:ok, comment} ->
        goal_id = activity.content["goal_id"]

        goal =
          Map.get_lazy(resources.goals, goal_id, fn ->
            raise KeyError, key: goal_id
          end)

        activity = Map.fetch!(resources.activities, activity.id)

        {:ok, GoalCheckInCommentedEmail.buffered_item(person, activity, {goal, comment})}
    end
  end

  defp buffered_item(person, activity, _resources), do: buffered_item(person, activity)

  defp fetch_resource!(resources, id, schema) do
    case Map.fetch(resources, id) do
      {:ok, resource} -> resource
      :error -> raise Ecto.NoResultsError, queryable: schema
    end
  end

  def buffered_item(person, activity) do
    module = email_module(activity)

    if Code.ensure_loaded?(module) and function_exported?(module, :buffered_item, 2) do
      case apply(module, :buffered_item, [person, activity]) do
        :skip -> :skip
        item -> {:ok, item}
      end
    else
      Logger.warning("Activity #{activity.action} does not have buffered_item/2 implemented, skipping digest item")
      :skip
    end
  rescue
    ArgumentError ->
      Logger.warning("Activity #{activity.action} does not map to a known email module, skipping digest item")
      :skip
  end

  defp email_module(activity) do
    String.to_existing_atom("Elixir.OperatelyEmail.Emails.#{Macro.camelize(activity.action)}Email")
  end
end
