defmodule Operately.Messages.Notifications do
  alias Operately.Access.BindedPeopleLoader
  alias Operately.Messages.{Message, Owner}
  alias Operately.Notifications.{Subscriber, SubscribersLoader}
  alias Operately.Repo

  def get_subscribers(message_or_id, opts \\ [])
  def get_subscribers(id, opts) when is_binary(id) do
    case Repo.get(Message, id) do
      nil -> []
      message -> get_subscribers(message, opts)
    end
  end

  def get_subscribers(%Message{} = message, opts) do
    message = Repo.preload(message, Owner.subscriber_preloads(message))
    {context, candidates} = delivery_candidates(message)

    SubscribersLoader.load_for_notifications(%{message | access_context: context}, Enum.map(candidates, & &1.person), Keyword.get(opts, :ignore, []))
  end

  def edit_subscriber_ids(message_id, opts) do
    message_id
    |> get_subscribers(opts)
    |> Message.authorized_person_ids(id: message_id)
  end

  def potential_subscribers(message) do
    {context, candidates} = eligible_subscribers(message)
    message = SubscribersLoader.preload_subscriptions(%{message | access_context: context})
    Subscriber.from_message(message, candidates)
  end

  defp delivery_candidates(%Message{messages_board_id: id} = message) when not is_nil(id), do: Owner.subscribers(message)
  defp delivery_candidates(message), do: eligible_subscribers(message)

  defp eligible_subscribers(message) do
    {context, candidates} = Owner.subscribers(message)
    allowed = MapSet.new(BindedPeopleLoader.load(context.id), & &1.id)
    {context, Enum.filter(candidates, &MapSet.member?(allowed, &1.person.id))}
  end
end
