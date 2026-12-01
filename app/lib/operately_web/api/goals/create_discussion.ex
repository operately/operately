defmodule OperatelyWeb.Api.Goals.CreateDiscussion do
  @moduledoc """
  Creates a new discussion for a goal.
  """

  use TurboConnect.Mutation
  use OperatelyWeb.Api.Helpers

  alias Operately.Goals.{Goal, Permissions}
  alias Operately.Operations.DiscussionPosting
  alias OperatelyWeb.Api.Serializer

  inputs do
    field :goal_id, :id, null: false
    field :title, :string, null: false
    field :message, :json, null: false
    field? :send_notifications_to_everyone, :boolean, null: false, default: false, external_default: true
    field? :subscriber_ids, list_of(:id), null: false, default: []
  end

  outputs do
    field :discussion, :discussion, null: false
  end

  def call(conn, inputs) do
    attrs = %{
      title: inputs.title,
      content: inputs.message,
      send_to_everyone: inputs[:send_notifications_to_everyone],
      subscriber_ids: inputs[:subscriber_ids]
    }

    with {:ok, goal} <- Goal.get(me(conn), id: inputs.goal_id),
         {:ok, :allowed} <- Permissions.check(goal.request_info.access_level, :can_edit, company_read_only: company_read_only(conn)),
         {:ok, message} <- DiscussionPosting.run(me(conn), goal, attrs) do
      {:ok, %{discussion: Serializer.serialize(message)}}
    else
      {:error, %Ecto.Changeset{}} -> {:error, :bad_request}
      error -> error
    end
  end
end
