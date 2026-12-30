defmodule OperatelyWeb.Api.Notifications.MarkAsRead do
  @moduledoc """
  Marks a notification as read for the current user.
  """

  use TurboConnect.Mutation
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Notifications
  alias Operately.Notifications.Notification

  inputs do
    field :id, :id, null: false
  end

  def call(conn, inputs) do
    case Repo.get_by(Notification, id: inputs.id, person_id: me(conn).id) do
      nil ->
        {:error, :not_found}

      notification ->
        Notifications.mark_as_read(notification)
        {:ok, %{}}
    end
  end
end
