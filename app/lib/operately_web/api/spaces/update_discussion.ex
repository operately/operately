defmodule OperatelyWeb.Api.Spaces.UpdateDiscussion do
  @moduledoc """
  Updates a space discussion.
  """

  use Gettext, backend: OperatelyWeb.Gettext
  use TurboConnect.Mutation
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Groups.Permissions
  alias Operately.Operations.DiscussionEditing
  alias Operately.Messages.Message

  inputs do
    field :id, :id, null: false
    field? :title, :string, null: true
    field? :body, :json, null: true
    field? :state, :discussion_state, null: true
    field? :scheduled_at, :datetime, null: true
    field? :edit_notification_recipient_ids, list_of(:id), null: true
  end

  outputs do
    field :discussion, :discussion, null: false
  end

  def call(conn, inputs) do
    recipients = Inputs.optional_list(inputs, conn.body_params, :edit_notification_recipient_ids)
    attrs = Map.put(inputs, :edit_notification_recipients, recipients || :all_subscribers)

    Action.new()
    |> run(:me, fn -> find_me(conn) end)
    |> run(:message, fn ctx -> Message.get(ctx.me, id: inputs.id, opts: [getter_profile: :space_discussion]) end)
    |> run(:check_permissions, fn ctx -> Permissions.check(ctx.message.request_info.access_level, :can_edit, company_read_only: company_read_only(conn)) end)
    |> run(:operation, fn ctx -> DiscussionEditing.run(ctx.me, ctx.message, attrs) end)
    |> run(:serialized, fn ctx -> {:ok, %{discussion: Serializer.serialize(ctx.operation, level: :essential)}} end)
    |> respond()
  end

  defp respond(result) do
    case result do
      {:ok, ctx} -> {:ok, ctx.serialized}
      {:error, :id, _} -> {:error, :bad_request}
      {:error, :message, _} -> {:error, :not_found}
      {:error, :check_permissions, _} -> {:error, :forbidden}
      {:error, :operation, %{error: :not_found}} -> {:error, :not_found}
      {:error, :operation, %{error: :forbidden}} -> {:error, :forbidden}
      {:error, :operation, %{error: :scheduled_at_must_be_in_the_future}} ->
        {:error, :bad_request, gettext("Scheduled time must be in the future")}
      {:error, :operation, %{error: :invalid_schedule}} -> {:error, :bad_request}
      {:error, :operation, %{error: %Ecto.Changeset{}}} -> {:error, :bad_request}
      {:error, :operation, _} -> {:error, :internal_server_error}
      _ -> {:error, :internal_server_error}
    end
  end
end
