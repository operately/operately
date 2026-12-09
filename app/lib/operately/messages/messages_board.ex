defmodule Operately.Messages.MessagesBoard do
  use Operately.Schema

  schema "messages_boards" do
    belongs_to :space, Operately.Groups.Group, foreign_key: :space_id

    field :name, :string
    field :description, :map

    has_many :messages, Operately.Messages.Message, foreign_key: :messages_board_id

    timestamps()
  end

  def changeset(attrs) do
    changeset(%__MODULE__{}, attrs)
  end

  def changeset(update, attrs) do
    update
    |> cast(attrs, [:space_id, :name, :description])
    |> validate_required([:space_id, :name])
  end

  #
  # After load hooks
  #

  def load_messages_comments_count(boards) when is_list(boards) do
    case Enum.flat_map(boards, & &1.messages) do
      [] ->
        boards

      messages ->
        messages_by_id =
          messages
          |> Operately.Messages.Message.load_comments_count()
          |> Map.new(&{&1.id, &1})

        Enum.map(boards, fn board ->
          %{board | messages: Enum.map(board.messages, &Map.fetch!(messages_by_id, &1.id))}
        end)
    end
  end
end
