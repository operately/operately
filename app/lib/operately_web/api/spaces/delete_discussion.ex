defmodule OperatelyWeb.Api.Spaces.DeleteDiscussion do
  @moduledoc """
  Permanently deletes a space discussion and its comments.
  """

  use TurboConnect.Mutation
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Operations.MessageDeleting
  alias Operately.Messages.Permissions
  alias Operately.Messages.Message

  inputs do
    field :id, :id, null: false
  end

  def call(conn, inputs) do
    with(
      {:ok, me} <- find_me(conn),
      {:ok, message} <- Message.get(me, id: inputs.id, opts: [getter_profile: :space_discussion]),
      {:ok, :allowed} <- Permissions.check_delete(me, message, company_read_only: company_read_only(conn)),
      {:ok, _} <- MessageDeleting.run(me, message)
    ) do
      {:ok, %{}}
    else
      {:error, :forbidden} -> {:error, :forbidden}
      {:error, :not_found} -> {:error, :not_found}
      {:error, _} -> {:error, :internal_server_error}
    end
  end
end
