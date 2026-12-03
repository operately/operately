defmodule Operately.Notifications.DigestItems do
  import Ecto.Query

  alias Operately.Messages.Message
  alias Operately.Projects.{CheckIn, Project}
  alias Operately.Repo
  alias OperatelyEmail.Emails.DiscussionEditingEmail
  alias OperatelyEmail.Emails.ProjectCheckInSubmittedEmail

  require Logger

  def build(notifications, person) do
    check_in_resources = load_check_in_resources(notifications)
    discussion_resources = load_discussion_resources(notifications)

    {digest_items, included_notifications} =
      Enum.reduce(notifications, {[], []}, fn notification, {items, included} ->
        activity = notification.activity

        case buffered_item(person, activity, check_in_resources, discussion_resources) do
          {:ok, item} ->
            {[item | items], [notification | included]}

          :skip ->
            {items, included}
        end
      end)

    {Enum.reverse(digest_items), Enum.reverse(included_notifications)}
  end

  defp load_discussion_resources(notifications) do
    discussion_edits =
      Enum.flat_map(notifications, fn notification ->
        activity = notification.activity

        case discussion_id(activity) do
          {:ok, id} -> [{activity, id}]
          :error -> []
        end
      end)

    case discussion_edits do
      [] ->
        nil

      _ ->
        activities = discussion_edits |> Enum.map(&elem(&1, 0)) |> Repo.preload(author: :company) |> Map.new(&{&1.id, &1})
        ids = discussion_edits |> Enum.map(&elem(&1, 1)) |> Enum.uniq()
        messages = Message.list(:system, opts: [ids: ids, preload: :space]) |> Map.new(&{&1.id, &1})

        %{activities: activities, messages: messages}
    end
  end

  defp discussion_id(%{action: "discussion_editing", content: %{"discussion_id" => id}}) when is_binary(id), do: Ecto.UUID.cast(id)
  defp discussion_id(_activity), do: :error

  defp load_check_in_resources(notifications) do
    activities =
      notifications
      |> Enum.map(& &1.activity)
      |> Enum.filter(&(&1.action == "project_check_in_submitted"))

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

  defp buffered_item(person, activity, check_in_resources, discussion_resources) do
    case discussion_id(activity) do
      {:ok, id} ->
        activity = Map.fetch!(discussion_resources.activities, activity.id)

        {:ok, message} =
          case Map.fetch(discussion_resources.messages, id) do
            {:ok, message} -> {:ok, message}
            :error -> {:error, :not_found}
          end

        {:ok, DiscussionEditingEmail.buffered_item(person, activity, message)}

      :error ->
        buffered_item(person, activity, check_in_resources)
    end
  end

  defp buffered_item(person, %{action: "project_check_in_submitted", content: %{"project_id" => project_id, "check_in_id" => check_in_id}} = activity, resources)
       when is_binary(project_id) and is_binary(check_in_id) do
    activity = Map.fetch!(resources.activities, activity.id)
    project = fetch_resource!(resources.projects, project_id, Project)
    check_in = fetch_resource!(resources.check_ins, check_in_id, CheckIn)

    {:ok, ProjectCheckInSubmittedEmail.buffered_item(person, activity, {project, check_in})}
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
