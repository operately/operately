defmodule OperatelyWeb.Api.Goals.PublishDiscussion do
  @moduledoc """
  Publishes a draft or scheduled goal discussion.
  """

  use TurboConnect.Mutation
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Messages
  alias Operately.Messages.Permissions
  alias Operately.Operations.DiscussionPublishing

  inputs do
    field :id, :id, null: false
  end

  outputs do
    field :discussion, :discussion, null: false
  end

  def call(conn, inputs) do
    person = me(conn)

    with {:ok, %{goal_id: goal_id} = message} when not is_nil(goal_id) <- Messages.get_discussion(person, id: inputs.id),
         {:ok, :allowed} <- Permissions.check(message.request_info.access_level, :can_edit, company_read_only: company_read_only(conn)),
         {:ok, published} <- DiscussionPublishing.run(person, message) do
      {:ok, %{discussion: Serializer.serialize(published)}}
    else
      {:ok, %Messages.Message{}} -> {:error, :not_found}
      error -> error
    end
  end
end
