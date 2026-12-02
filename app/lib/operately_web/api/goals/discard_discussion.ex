defmodule OperatelyWeb.Api.Goals.DiscardDiscussion do
  @moduledoc """
  Discards a draft or scheduled goal discussion.
  """

  use TurboConnect.Mutation
  use OperatelyWeb.Api.Helpers

  alias Operately.Messages
  alias Operately.Messages.Permissions
  alias Operately.Operations.MessageArchiving

  inputs do
    field :id, :id, null: false
  end

  def call(conn, inputs) do
    person = me(conn)

    with {:ok, %{goal_id: goal_id} = message} when not is_nil(goal_id) <- Messages.get_discussion(person, id: inputs.id),
         {:ok, :allowed} <- Permissions.check_archive(person, message, company_read_only: company_read_only(conn)),
         {:ok, _} <- MessageArchiving.run(person, message) do
      {:ok, %{}}
    else
      {:ok, %Messages.Message{}} -> {:error, :not_found}
      error -> error
    end
  end
end
