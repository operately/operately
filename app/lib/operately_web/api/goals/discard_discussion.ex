defmodule OperatelyWeb.Api.Goals.DiscardDiscussion do
  @moduledoc """
  Discards a draft or scheduled goal discussion.
  """

  use TurboConnect.Mutation
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Messages
  alias Operately.Messages.Permissions
  alias Operately.Operations.MessageDeleting

  inputs do
    field :id, :id, null: false
  end

  def call(conn, inputs) do
    person = me(conn)

    with {:ok, %{goal_id: goal_id} = message} when not is_nil(goal_id) <- Messages.get_discussion(person, id: inputs.id),
         {:ok, :allowed} <- Permissions.check_delete(person, message, company_read_only: company_read_only(conn)),
         {:ok, _} <- MessageDeleting.run(person, message) do
      {:ok, %{}}
    else
      {:ok, %Messages.Message{}} -> {:error, :not_found}
      error -> error
    end
  end
end
