defmodule OperatelyWeb.Api.Projects.Discussions do
  alias Operately.Messages.Message
  alias Operately.Operations.{DiscussionEditing, DiscussionPosting}
  alias Operately.Projects.Project
  alias __MODULE__, as: Discussions
  alias OperatelyWeb.Api.Serializer

  defmodule Get do
    @moduledoc """
    Retrieves a single project discussion by ID with optional related data.
    """

    use TurboConnect.Query
    use OperatelyWeb.Api.EndpointHelpers
    use Gettext, backend: OperatelyWeb.Gettext

    inputs do
      field :id, :id

      field? :include_unread_notifications, :boolean, default: false
      field? :include_permissions, :boolean, default: true
      field? :include_subscriptions_list, :boolean, default: false
      field? :include_potential_subscribers, :boolean, default: false
      field? :include_unread_project_notifications, :boolean, default: false
      field? :include_project, :boolean, default: false
      field? :include_space, :boolean, default: false
    end

    outputs do
      field :discussion, :discussion
    end

    def call(conn, inputs) do
      case Operately.Messages.get_discussion(me(conn), id: inputs.id) do
        {:ok, %{project_id: project_id} = message} when not is_nil(project_id) ->
          message = Repo.preload(message, preload(inputs))
          message = Enum.reduce(after_load(conn, inputs), message, fn hook, message -> hook.(message) end)
          {:ok, %{discussion: Serializer.serialize(message, level: :full)}}

        _ ->
          {:error, :not_found, gettext("Discussion not found")}
      end
    end

    defp preload(inputs) do
      Inputs.parse_includes(inputs,
        always_include: [:author, reactions: :person],
        include_subscriptions_list: :subscription_list,
        include_project: :project,
        include_space: :project,
        include_potential_subscribers: [project: [:access_context, contributors: :person]]
      )
    end

    defp after_load(conn, inputs) do
      person = me(conn)

      Inputs.parse_includes(inputs,
        include_unread_notifications: Operately.Notifications.UnreadNotificationsLoader.load(person),
        include_space: fn message ->
          case Operately.Groups.Group.get(person, id: message.project.group_id) do
            {:ok, space} -> %{message | space: space}
            {:error, :not_found} -> %{message | space: nil}
          end
        end,
        include_potential_subscribers: &Message.set_potential_subscribers/1,
        include_permissions: &Message.set_permissions(&1, company_read_only(conn))
      )
    end
  end

  defmodule List do
    @moduledoc """
    Lists published project discussions. Set include_my_drafts to also include your drafts and scheduled discussions.
    """

    use TurboConnect.Query
    use OperatelyWeb.Api.EndpointHelpers

    inputs do
      field :project_id, :id
      field? :include_my_drafts, :boolean, null: false, default: false
    end

    outputs do
      field :discussions, list_of(:discussion)
    end

    def call(conn, inputs) do
      with {:ok, project} <- Discussions.find_project(conn, inputs.project_id, :can_view) do
        draft_author = if inputs[:include_my_drafts], do: me(conn)
        messages = Project.list_discussions(project.id, draft_author)
        {:ok, %{discussions: Serializer.serialize(messages)}}
      end
    end
  end

  defmodule Create do
    @moduledoc """
    Creates a new project discussion.
    """

    use TurboConnect.Mutation
    use OperatelyWeb.Api.EndpointHelpers

    inputs do
      field :project_id, :id
      field :title, :string
      field :message, :json
      field? :post_as_draft, :boolean, null: false, default: false
      field? :scheduled_at, :datetime, null: true
      field? :send_notifications_to_everyone, :boolean, null: false, default: false, external_default: true
      field? :subscriber_ids, list_of(:id), null: false, default: []
    end

    outputs do
      field :discussion, :discussion
    end

    def call(conn, inputs) do
      attrs = %{
        title: inputs.title,
        content: inputs.message,
        post_as_draft: inputs[:post_as_draft],
        scheduled_at: inputs[:scheduled_at],
        send_to_everyone: inputs[:send_notifications_to_everyone],
        subscriber_ids: inputs[:subscriber_ids]
      }

      with {:ok, project} <- Discussions.find_project(conn, inputs.project_id, :can_edit) do
        DiscussionPosting.run(me(conn), project, attrs) |> Discussions.write_response()
      end
    end
  end

  defmodule Update do
    @moduledoc """
    Updates the content or publication state of a project discussion.
    """

    use TurboConnect.Mutation
    use OperatelyWeb.Api.EndpointHelpers

    inputs do
      field :id, :id
      field? :title, :string, null: false
      field? :message, :json, null: false
      field? :state, :discussion_state, null: true
      field? :scheduled_at, :datetime, null: true
      field? :subscriber_ids, list_of(:id), default: []
      field? :edit_notification_recipient_ids, list_of(:id), null: true
    end

    outputs do
      field :discussion, :discussion
    end

    def call(conn, inputs) do
      recipients = Inputs.optional_list(inputs, conn.body_params, :edit_notification_recipient_ids)

      attrs = %{
        title: inputs[:title],
        body: inputs[:message],
        state: inputs[:state],
        scheduled_at: inputs[:scheduled_at],
        edit_notification_recipients: recipients || :all_subscribers
      }

      with {:ok, message} <- Discussions.find_discussion_for_edit(conn, inputs.id) do
        DiscussionEditing.run(me(conn), message, attrs)
        |> Discussions.write_response()
      end
    end
  end

  defmodule Publish do
    @moduledoc """
    Publishes a draft or scheduled project discussion.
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

      with {:ok, %{project_id: project_id} = message} when not is_nil(project_id) <- Messages.get_discussion(person, id: inputs.id),
           {:ok, :allowed} <- Permissions.check(message.request_info.access_level, :can_edit, company_read_only: company_read_only(conn)),
           {:ok, published} <- DiscussionPublishing.run(person, message) do
        {:ok, %{discussion: Serializer.serialize(published)}}
      else
        {:ok, %Messages.Message{}} -> {:error, :not_found}
        error -> error
      end
    end
  end

  defmodule Discard do
    @moduledoc """
    Discards a draft or scheduled project discussion.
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

      with {:ok, %{project_id: project_id} = message} when not is_nil(project_id) <- Messages.get_discussion(person, id: inputs.id),
           {:ok, :allowed} <- Permissions.check_delete(person, message, company_read_only: company_read_only(conn)),
           {:ok, _} <- MessageDeleting.run(person, message) do
        {:ok, %{}}
      else
        {:ok, %Messages.Message{}} -> {:error, :not_found}
        error -> error
      end
    end
  end

  use Gettext, backend: OperatelyWeb.Gettext
  import OperatelyWeb.Api.Helpers, only: [company_read_only: 1, me: 1]
  alias Operately.Projects.Permissions

  def find_project(conn, id, permission) do
    case Project.get(me(conn), id: id) do
      {:ok, project} -> authorize(conn, project, permission)
      {:error, :not_found} -> {:error, :not_found, gettext("Project not found")}
    end
  end

  def find_discussion_for_edit(conn, id) do
    case Operately.Messages.get_discussion(me(conn), id: id) do
      {:ok, %{project_id: project_id} = message} when not is_nil(project_id) -> authorize(conn, message, :can_edit)
      _ -> {:error, :not_found, gettext("Discussion not found")}
    end
  end

  defp authorize(conn, resource, permission) do
    case Permissions.check(resource.request_info.access_level, permission, company_read_only: company_read_only(conn)) do
      {:ok, :allowed} -> {:ok, resource}
      {:error, :forbidden} -> {:error, :not_found}
    end
  end

  def write_response({:ok, message}), do: {:ok, %{discussion: Serializer.serialize(message)}}
  def write_response({:error, :scheduled_at_must_be_in_the_future}), do: {:error, :bad_request, gettext("Scheduled time must be in the future")}
  def write_response({:error, :invalid_schedule}), do: {:error, :bad_request}
  def write_response({:error, %Ecto.Changeset{}}), do: {:error, :bad_request}
  def write_response({:error, :forbidden}), do: {:error, :not_found}
  def write_response({:error, :not_found} = error), do: error
  def write_response({:error, _reason}), do: {:error, :internal_server_error}
end
