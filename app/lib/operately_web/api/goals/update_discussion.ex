defmodule OperatelyWeb.Api.Goals.UpdateDiscussion do
  @moduledoc """
  Updates the content or publication state of a goal discussion.
  """

  use Gettext, backend: OperatelyWeb.Gettext
  use TurboConnect.Mutation
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Goals.Permissions
  alias Operately.Messages
  alias Operately.Operations.DiscussionEditing

  inputs do
    field :discussion_id, :id, null: false
    field? :title, :string, null: false
    field? :message, :json, null: false
    field? :state, :discussion_state, null: true
    field? :scheduled_at, :datetime, null: true
    field? :edit_notification_recipient_ids, list_of(:id), null: true
  end

  def call(conn, inputs) do
    person = me(conn)
    recipients = Inputs.optional_list(inputs, conn.body_params, :edit_notification_recipient_ids)

    attrs = %{
      title: inputs[:title],
      body: inputs[:message],
      state: inputs[:state],
      scheduled_at: inputs[:scheduled_at],
      edit_notification_recipients: recipients || :all_subscribers
    }

    with {:ok, %{goal_id: goal_id} = message} when not is_nil(goal_id) <- Messages.get_discussion(person, id: inputs.discussion_id),
         {:ok, :allowed} <- Permissions.check(message.request_info.access_level, :can_edit, company_read_only: company_read_only(conn)),
         {:ok, _} <- DiscussionEditing.run(person, message, attrs) do
      {:ok, %{}}
    else
      {:ok, %Messages.Message{}} -> {:error, :not_found}
      {:error, :scheduled_at_must_be_in_the_future} -> {:error, :bad_request, gettext("Scheduled time must be in the future")}
      {:error, :invalid_schedule} -> {:error, :bad_request}
      {:error, %Ecto.Changeset{}} -> {:error, :bad_request}
      error -> error
    end
  end
end
