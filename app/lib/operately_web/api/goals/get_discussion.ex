defmodule OperatelyWeb.Api.Goals.GetDiscussion do
  @moduledoc """
  Retrieves a published goal discussion by its discussion ID.
  """

  use TurboConnect.Query
  use OperatelyWeb.Api.Helpers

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

    preloads = [:author, :subscription_list, reactions: :person]

    with {:ok, message} <- Message.get(person, id: inputs.id, opts: [getter_profile: :goal_discussion, preload: preloads]),
         {:ok, goal} <- Goal.get(person, id: message.goal_id, opts: [auth_preload: [:group]]) do
      message =
        message
        |> Operately.Repo.preload(Owner.subscriber_preloads(message))
        |> Message.set_potential_subscribers()
        |> UnreadNotificationsLoader.load(person)
      message = %{message | goal: Goal.preload_permissions(goal, goal.request_info.access_level, company_read_only(conn))}
      [message] = Message.load_comments_count([message])
      {:ok, %{discussion: Serializer.serialize(message, level: :full)}}
    end
  end
end
