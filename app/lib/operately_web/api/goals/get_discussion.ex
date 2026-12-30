defmodule OperatelyWeb.Api.Goals.GetDiscussion do
  @moduledoc """
  Retrieves a published goal discussion or the caller's unpublished discussion by ID.
  """

  use TurboConnect.Query
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Goals.Goal
  alias Operately.Messages.{Message, Owner}
  alias Operately.Notifications.UnreadNotificationsLoader
  alias OperatelyWeb.Api.Serializer

  inputs do
    field :id, :id, null: false
  end

  outputs do
    field :discussion, :discussion, null: false
  end

  def call(conn, inputs) do
    person = me(conn)

    with {:ok, %{goal_id: goal_id} = message} when not is_nil(goal_id) <- Operately.Messages.get_discussion(person, id: inputs.id),
         {:ok, goal} <- Goal.get(person, id: goal_id, opts: [auth_preload: [:group]]) do
      message =
        message
        |> Repo.preload([:author, :subscription_list, reactions: :person] ++ Owner.subscriber_preloads(message))
        |> Message.set_potential_subscribers()
        |> UnreadNotificationsLoader.load(person)
      message = %{message | goal: Goal.preload_permissions(goal, goal.request_info.access_level, company_read_only(conn))}
      [message] = Message.load_comments_count([message])
      {:ok, %{discussion: Serializer.serialize(message, level: :full)}}
    else
      {:ok, %Message{}} -> {:error, :not_found}
      error -> error
    end
  end
end
