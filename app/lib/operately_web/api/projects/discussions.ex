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
    use OperatelyWeb.Api.Helpers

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
      opts = [preload: preload(inputs), after_load: after_load(conn, inputs)]

      with {:ok, message} <- Discussions.find_discussion(conn, inputs.id, :can_view, opts) do
        {:ok, %{discussion: Serializer.serialize(message, level: :full)}}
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
    Lists all discussions for a given project.
    """

    use TurboConnect.Query

    inputs do
      field :project_id, :id
    end

    outputs do
      field :discussions, list_of(:discussion)
    end

    def call(conn, inputs) do
      with {:ok, project} <- Discussions.find_project(conn, inputs.project_id, :can_view) do
        messages = Project.list_discussions(project.id)
        {:ok, %{discussions: Serializer.serialize(messages)}}
      end
    end
  end

  defmodule Create do
    @moduledoc """
    Creates a new project discussion.
    """

    use TurboConnect.Mutation
    use OperatelyWeb.Api.Helpers

    inputs do
      field :project_id, :id
      field :title, :string
      field :message, :json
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
        subscriber_ids: inputs.subscriber_ids,
        send_to_everyone: inputs.send_notifications_to_everyone
      }

      with {:ok, project} <- Discussions.find_project(conn, inputs.project_id, :can_edit) do
        DiscussionPosting.run(me(conn), project, attrs) |> Discussions.write_response()
      end
    end
  end

  defmodule Update do
    @moduledoc """
    Updates an existing project discussion's title and/or message.
    """

    use TurboConnect.Mutation
    use OperatelyWeb.Api.Helpers

    inputs do
      field :id, :id
      field :title, :string
      field :message, :json
      field? :subscriber_ids, list_of(:id), default: []
    end

    outputs do
      field :discussion, :discussion
    end

    def call(conn, inputs) do
      with {:ok, message} <- Discussions.find_discussion(conn, inputs.id, :can_edit) do
        DiscussionEditing.run(me(conn), message, %{title: inputs.title, body: inputs.message})
        |> Discussions.write_response()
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

  def find_discussion(conn, id, permission, opts \\ []) do
    case Message.get(me(conn), id: id, opts: Keyword.put(opts, :getter_profile, :project_discussion)) do
      {:ok, message} -> authorize(conn, message, permission)
      {:error, :not_found} -> {:error, :not_found, gettext("Discussion not found")}
    end
  end

  defp authorize(conn, resource, permission) do
    case Permissions.check(resource.request_info.access_level, permission, company_read_only: company_read_only(conn)) do
      {:ok, :allowed} -> {:ok, resource}
      {:error, :forbidden} -> {:error, :not_found}
    end
  end

  def write_response({:ok, message}), do: {:ok, %{discussion: Serializer.serialize(message)}}
  def write_response({:error, %Ecto.Changeset{}}), do: {:error, :bad_request}
  def write_response({:error, :forbidden}), do: {:error, :not_found}
  def write_response({:error, :not_found} = error), do: error
  def write_response({:error, _reason}), do: {:error, :internal_server_error}
end
