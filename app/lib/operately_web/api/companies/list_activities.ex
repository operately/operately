defmodule OperatelyWeb.Api.Companies.ListActivities do
  @moduledoc """
  Lists activities for a company.

  Returns all matching activities by default. Set paginate to true for 20-item
  pages, passing next_cursor as cursor to fetch older activities.
  """

  use Gettext, backend: OperatelyWeb.Gettext
  use TurboConnect.Query
  use OperatelyWeb.Api.Helpers

  alias Operately.Repo
  alias Operately.Activities.Activity
  alias Operately.Activities.Preloader
  alias Operately.Companies.ShortId

  import Operately.Access.Filters, only: [filter_by_view_access: 2]
  import Ecto.Query, only: [from: 2, limit: 2]

  @page_size 20

  @actions_requiring_node ~w(
    resource_hub_file_commented resource_hub_file_edited
    resource_hub_link_commented resource_hub_link_created resource_hub_link_edited
  )
  @resource_hub_resource_actions @actions_requiring_node ++ [
    "resource_hub_document_commented",
    "resource_hub_document_inline_thread_resolution_changed",
    "resource_hub_document_created",
    "resource_hub_document_edited",
    "resource_hub_document_public_sharing_changed",
    "resource_hub_parent_folder_edited"
  ]

  inputs do
    field :scope_id, :string, null: false
    field :scope_type, :activity_scope_type, null: false
    field :actions, list_of(:string), null: false
    field? :cursor, :string, null: true
    field? :paginate, :boolean, default: false, null: false
  end

  outputs do
    field :activities, list_of(:activity), null: false
    field :next_cursor, :string, null: true
  end

  def call(conn, inputs) do
    with {:ok, cursor} <- decode_cursor(inputs[:cursor]) do
      {:ok, scope_id} = decode_scope_id(inputs)
      {activities, next_cursor} = load_activities(me(conn), scope_id, inputs, cursor)

      {:ok, %{activities: OperatelyWeb.Api.Serializers.Activity.serialize(activities), next_cursor: next_cursor}}
    end
  end

  def decode_scope_id(inputs) do
    case inputs[:scope_type] do
      :company ->
        scope_id = id_without_comments(inputs[:scope_id])
        {:ok, id} = ShortId.decode(scope_id)
        company = Operately.Repo.get_by(Operately.Companies.Company, short_id: id)
        {:ok, company.id}

      _ ->
        {:ok, scope_id} = decode_id(inputs.scope_id)
        {:ok, scope_id}
    end
  end

  #
  # Loading data
  #

  defp load_activities(person, scope_id, inputs, cursor) do
    {page, next_cursor} =
      build_query(person, scope_id, inputs, cursor)
      |> fetch_activities(inputs[:paginate] == true)

    activities =
      page
      |> Repo.preload([:comment_thread, :author])
      |> Enum.map(&Operately.Activities.cast_content/1)
      |> Preloader.preload()

    {activities, next_cursor}
  end

  def build_query(person, scope_id, inputs, cursor \\ nil) do
    Activity
    |> limit_search_to_current_company(person.company_id)
    |> scope_query(inputs.scope_type, scope_id)
    |> filter_by_action(inputs[:actions] || [])
    |> filter_deleted_resource_hub_resources()
    |> filter_by_view_access(person.id)
    |> before_cursor(cursor)
    |> order_desc()
  end

  defp fetch_activities(query, false), do: {Repo.all(query), nil}

  defp fetch_activities(query, true) do
    results = query |> limit(@page_size + 1) |> Repo.all()
    {page, remaining} = Enum.split(results, @page_size)
    next_cursor = if remaining != [], do: encode_cursor(List.last(page))
    {page, next_cursor}
  end

  defp before_cursor(query, nil), do: query

  defp before_cursor(query, cursor) do
    from a in query,
      where: a.inserted_at < ^cursor.inserted_at or (a.inserted_at == ^cursor.inserted_at and a.id < ^cursor.id)
  end

  def limit_search_to_current_company(query, company_id) do
    from a in query, where: fragment("? ->> ? = ?", a.content, "company_id", ^company_id)
  end

  def scope_query(query, :person, scope_id) do
    from a in query, where: a.author_id == ^scope_id
  end

  def scope_query(query, scope_type, scope_id) do
    from a in query, where: fragment("? ->> ? = ?", a.content, ^"#{scope_type}_id", ^scope_id)
  end

  def order_desc(query) do
    from a in query, order_by: [desc: a.inserted_at, desc: a.id]
  end

  def filter_by_action(query, []) do
    from a in query, where: a.action not in ^Activity.deprecated_actions()
  end

  def filter_by_action(query, actions) do
    from a in query, where: a.action in ^actions and a.action not in ^Activity.deprecated_actions()
  end

  def filter_deleted_resource_hub_resources(query) do
    from a in query,
      left_join: n in "resource_nodes",
      on: a.action in ^@resource_hub_resource_actions and n.id == fragment("(? ->> 'node_id')::uuid", a.content),
      where: is_nil(n.deleted_at),
      # Files and links lose their nodes on deletion. Older activities for other resource types can omit the node.
      where:
        not is_nil(n.id) or
          (a.action not in ^@actions_requiring_node and
             (a.action != "resource_hub_parent_folder_edited" or fragment("COALESCE(? ->> 'resource_type', '') NOT IN ('file', 'link')", a.content))),
      where:
        a.action != "resource_hub_file_created" or
          fragment(
            "NOT EXISTS (SELECT 1 FROM jsonb_array_elements(? -> 'files') file_ref LEFT JOIN resource_nodes n ON n.id = ((file_ref ->> 'node_id')::uuid) WHERE n.id IS NULL OR n.deleted_at IS NOT NULL)",
            a.content
          )
  end

  defp decode_cursor(nil), do: {:ok, nil}

  defp decode_cursor(cursor) do
    with {:ok, json} <- Base.url_decode64(cursor, padding: false),
         {:ok, %{"inserted_at" => timestamp, "id" => id}} when is_binary(timestamp) and is_binary(id) <- Jason.decode(json),
         {:ok, inserted_at} <- NaiveDateTime.from_iso8601(timestamp),
         {:ok, id} <- Ecto.UUID.cast(id) do
      {:ok, %{inserted_at: inserted_at, id: id}}
    else
      _ -> {:error, :bad_request, gettext("Invalid activity cursor")}
    end
  end

  defp encode_cursor(activity) do
    %{inserted_at: NaiveDateTime.to_iso8601(activity.inserted_at), id: activity.id}
    |> Jason.encode!()
    |> Base.url_encode64(padding: false)
  end
end
