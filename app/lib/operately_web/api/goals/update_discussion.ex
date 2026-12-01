defmodule OperatelyWeb.Api.Goals.UpdateDiscussion do
  @moduledoc """
  Updates a published goal discussion by its discussion ID.
  """

  use TurboConnect.Mutation
  use OperatelyWeb.Api.Helpers

  alias Operately.Goals.Permissions
  alias Operately.Messages.Message
  alias Operately.Operations.DiscussionEditing

  inputs do
    field :discussion_id, :id, null: false
    field :title, :string, null: false
    field :message, :json, null: false
  end

  def call(conn, inputs) do
    person = me(conn)

    with {:ok, message} <- Message.get(person, id: inputs.discussion_id, opts: [getter_profile: :goal_discussion]),
         {:ok, :allowed} <- Permissions.check(message.request_info.access_level, :can_edit, company_read_only: company_read_only(conn)),
         {:ok, _} <- DiscussionEditing.run(person, message, %{title: inputs.title, body: inputs.message}) do
      {:ok, %{}}
    else
      {:error, %Ecto.Changeset{}} -> {:error, :bad_request}
      error -> error
    end
  end
end
