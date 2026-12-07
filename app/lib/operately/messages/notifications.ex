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
    {context, candidates} = eligible_subscribers(message)

    SubscribersLoader.load_for_notifications(%{message | access_context: context}, Enum.map(candidates, & &1.person), Keyword.get(opts, :ignore, []))
  end

  def potential_subscribers(message) do
    {context, candidates} = eligible_subscribers(message)
    message = SubscribersLoader.preload_subscriptions(%{message | access_context: context})
    Subscriber.from_message(message, candidates)
  end

  defp eligible_subscribers(message) do
    {context, candidates} = Owner.subscribers(message)

    if message.messages_board_id do
      {context, candidates}
    else
      allowed = MapSet.new(BindedPeopleLoader.load(context.id), & &1.id)
      {context, Enum.filter(candidates, &MapSet.member?(allowed, &1.person.id))}
    end
  end
end
