defmodule Operately.Notifications.SubscribersLoader do
  import Ecto.Query, only: [from: 2]

  alias Operately.Repo
  alias Operately.Access.Binding

  @doc """
    Loads the IDs of people who should receive notifications for the given "resource".

    Parameters:
    - resource: struct which has a subscriptions list (e.g. message, project check-in, goal update).
      It must have `access_context` preloaded.

    - people: list of people who will be notified if resource.subscription_list.send_to_everyone == true.

    - ignore_ids: list of person IDs to exclude from the final result.
  """
  def load_for_notifications(resource, people, ignore_ids \\ []) do
    resource
    |> preload_subscriptions()
    |> recipient_ids(people)
    |> Enum.uniq()
    |> Enum.filter(&(not Enum.member?(ignore_ids, &1)))
  end

  @doc """
    Preloads a resource's subscriptions.

    Parameters:
    - resource: struct which has a subscriptions list (e.g. message, project check-in, goal update).
      It must have `access_context` preloaded.
  """
  def preload_subscriptions(resource) do
    query = from(subs in Operately.Notifications.Subscription,
      join: p in assoc(subs, :person),
      join: m in assoc(p, :access_group_memberships),
      join: g in assoc(m, :group),
      join: b in Binding, on: b.group_id == g.id and b.context_id == ^resource.access_context.id and b.access_level >= ^Binding.view_access(),
      preload: [person: p],
      select: subs
    )

    Repo.preload(resource, subscription_list: [subscriptions: query])
  end

  def recipient_ids(%{subscription_list: nil}, _people), do: []

  def recipient_ids(%{subscription_list: list = %{send_to_everyone: false}}, _) do
    Enum.filter(list.subscriptions, fn s -> not s.canceled end)
    |> Enum.map(&(&1.person_id))
  end

  def recipient_ids(%{subscription_list: %{send_to_everyone: true, subscriptions: subscriptions}}, people) do
    opted_out = for %{canceled: true, person_id: id} <- subscriptions, into: MapSet.new(), do: id
    ids = Enum.map(people, & &1.id) ++ Enum.map(subscriptions, & &1.person_id)

    Enum.reject(ids, &MapSet.member?(opted_out, &1))
  end
end
