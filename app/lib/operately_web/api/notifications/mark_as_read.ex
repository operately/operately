defmodule OperatelyWeb.Api.Notifications.MarkAsRead do
  @moduledoc """
  Marks a notification as read for the current user.
  """

  use TurboConnect.Mutation
  use OperatelyWeb.Api.Helpers

  alias Operately.Notifications

  inputs do
    field :id, :id, null: false
  end

  def call(conn, inputs) do
    case Notifications.get_notification_for_person(inputs.id, me(conn).id) do
      nil ->
        {:error, :not_found}

      notification ->
        Notifications.mark_as_read(notification)
        {:ok, %{}}
    end
  end
end
