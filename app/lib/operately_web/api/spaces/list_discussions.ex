defmodule OperatelyWeb.Api.Spaces.ListDiscussions do
  @moduledoc """
  Lists space discussions, with the caller's scheduled posts first.

  Set paginate to true for pages of 20. Pass next_cursor as cursor to continue.
  Drafts are returned separately on the first page only.
  """

  use Gettext, backend: OperatelyWeb.Gettext
  use TurboConnect.Query
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Access.Filters
  alias Operately.Messages.Message

  @page_size 20

  inputs do
    field :space_id, :id, null: false
    field? :include_author, :boolean, null: true
    field? :include_comments_count, :boolean, null: true
    field? :include_my_drafts, :boolean, null: true
    field? :paginate, :boolean, default: false, null: false
    field? :cursor, :string, null: true
  end

  outputs do
    field :discussions, list_of(:discussion), null: false
    field? :my_drafts, list_of(:discussion), null: true
    field :next_cursor, :string, null: true
  end

  def call(conn, inputs) do
    with {:ok, me} <- find_me(conn),
         {:ok, cursor} <- decode_cursor(inputs[:cursor]) do
      {messages, next_cursor} = load_messages(me, inputs, cursor)
      drafts = if is_nil(cursor), do: load_my_drafts(me, inputs), else: []

      {:ok,
       %{
         discussions: Serializer.serialize(messages, level: :essential),
         my_drafts: Serializer.serialize(drafts, level: :essential),
         next_cursor: next_cursor
       }}
    end
  end

  defp load_messages(me, inputs, cursor) do
    {page, next_cursor} =
      from(m in Message,
        join: b in assoc(m, :messages_board),
        where: b.space_id == ^inputs.space_id and (m.state == :published or (m.state == :scheduled and m.author_id == ^me.id)),
        order_by: [desc: m.state, asc: m.scheduled_at, desc: m.published_at, desc: m.id]
      )
      |> Filters.filter_by_view_access(me.id)
      |> after_cursor(cursor)
      |> fetch_page(inputs[:paginate] == true or not is_nil(cursor))

    {load_includes(page, inputs), next_cursor}
  end

  defp fetch_page(query, false), do: {Repo.all(query), nil}

  defp fetch_page(query, true) do
    results = Repo.all(from(m in query, limit: @page_size + 1))
    {page, remaining} = Enum.split(results, @page_size)
    next_cursor = if remaining != [], do: encode_cursor(List.last(page))
    {page, next_cursor}
  end

  defp after_cursor(query, nil), do: query

  defp after_cursor(query, {"scheduled", time, id}) do
    from(m in query,
      where: m.state == :published or m.scheduled_at > ^time or (m.scheduled_at == ^time and m.id < ^id)
    )
  end

  defp after_cursor(query, {"published", time, id}) do
    from(m in query,
      where: m.state == :published and (m.published_at < ^time or (m.published_at == ^time and m.id < ^id))
    )
  end

  defp encode_cursor(message) do
    time = if message.state == :scheduled, do: message.scheduled_at, else: message.published_at

    [message.state, time, message.id]
    |> Jason.encode!()
    |> Base.url_encode64(padding: false)
  end

  defp decode_cursor(nil), do: {:ok, nil}

  defp decode_cursor(cursor) do
    with {:ok, json} <- Base.url_decode64(cursor, padding: false),
         {:ok, [state, time, id]} when state in ["scheduled", "published"] and is_binary(time) and is_binary(id) <- Jason.decode(json),
         {:ok, timestamp, _} <- DateTime.from_iso8601(time),
         {:ok, uuid} <- Ecto.UUID.cast(id) do
      {:ok, {state, timestamp, uuid}}
    else
      _ -> {:error, :bad_request, gettext("Invalid discussion cursor")}
    end
  end

  defp load_my_drafts(me, inputs) do
    from(m in Message,
      join: b in assoc(m, :messages_board),
      where: b.space_id == ^inputs.space_id and m.author_id == ^me.id and m.state == :draft,
      order_by: [desc: m.inserted_at]
    )
    |> Filters.filter_by_view_access(me.id)
    |> Repo.all()
    |> load_includes(inputs)
  end

  defp load_includes(messages, inputs) do
    messages = Repo.preload(messages, Inputs.parse_includes(inputs, include_author: :author))
    if inputs[:include_comments_count], do: Message.load_comments_count(messages), else: messages
  end
end
