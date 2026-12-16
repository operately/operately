defmodule Operately.Messages do
  import Ecto.Query

  alias Operately.Repo
  alias Operately.Messages.Message

  def get_discussion(requester, filters) do
    opts = filters |> Keyword.get(:opts, []) |> Keyword.put(:getter_profile, :discussion)

    case Message.get(requester, Keyword.put(filters, :opts, opts)) do
      {:ok, %{messages_board_id: nil, state: state} = message} when state != :published and requester != :system ->
        if message.author_id == message.request_info.requester.id, do: {:ok, message}, else: {:error, :not_found}

      result ->
        result
    end
  end

  def list_messages(space_id) do
    from(m in Message, join: s in assoc(m, :space), where: s.id == ^space_id)
    |> Repo.all()
  end

  def create_message(attrs) do
    %Message{}
    |> Message.changeset(attrs)
    |> Operately.Blobs.Attachments.track(nil)
    |> Repo.insert()
  end

  def update_message(%Message{} = message, attrs) do
    message
    |> Message.changeset(attrs)
    |> Operately.Blobs.Attachments.track(nil)
    |> Repo.update()
  end

  alias Operately.Messages.MessagesBoard

  def get_messages_board(attrs) when is_list(attrs), do: Repo.get_by(MessagesBoard, attrs)
  def get_messages_board!(attrs) when is_list(attrs), do: Repo.get_by!(MessagesBoard, attrs)

  def create_messages_board(attrs) do
    %MessagesBoard{}
    |> MessagesBoard.changeset(attrs)
    |> Repo.insert()
  end
end
