defmodule Operately.Data.Change125MigratePublishedGoalDiscussions do
  @moduledoc """
  Moves published goal discussion threads to goal-owned messages with their original UUIDs.
  Run with legacy writers and workers stopped.
  """

  import Ecto.Query
  alias Operately.Repo

  # Unicode White_Space, independent of the database locale.
  @whitespace "\t\n\v\f\r \u0085\u00A0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200A\u2028\u2029\u202F\u205F\u3000"

  defmodule Thread do
    use Operately.Schema

    schema "comment_threads" do
      field :parent_type, :string
      field :parent_id, :binary_id
      field :subscription_list_id, :binary_id
      field :title, :string
      field :message, :map
      timestamps()
    end
  end

  def run do
    {:ok, :ok} = Repo.transaction(&migrate/0, timeout: :infinity)
    :ok
  end

  defp migrate do
    creations = from a in "activities", where: a.action == "goal_discussion_creation"

    # Verify both directions first. The thread's parent link then identifies the
    # same source set even after we clear the cascading activity foreign key.
    linked = from t in Thread, join: a in ^creations, on: a.comment_thread_id == t.id
    sources = from t in Thread, join: a in ^creations, on: t.parent_type == "activity" and t.parent_id == a.id
    validate_links!(linked, sources)
    validate_sources!(sources)

    ids = from t in sources, select: t.id
    count = Repo.aggregate(sources, :count)
    copy_messages!(sources, count)
    move_direct_targets!("comments", ids)
    move_direct_targets!("reactions", ids)
    move_subscriptions!(sources, count)
    detach_activities!(ids, count)
    migrate_edit_references!(creations)
    enqueue_search_refreshes!(ids)

    {deleted, _} = Repo.delete_all(from t in Thread, where: t.id in subquery(ids))
    ensure_count!("deleted threads", count, deleted)
  end

  defp enqueue_search_refreshes!(ids) do
    ids
    |> Repo.stream()
    |> Stream.chunk_every(100)
    |> Enum.each(fn batch ->
      %{"source_type" => "discussion", "source_ids" => batch}
      |> Oban.Job.new(worker: "Operately.Search.IndexUpdates.Worker", queue: :default, max_attempts: 5)
      |> Repo.insert!()
    end)
  end

  defp validate_links!(linked, sources) do
    wrong_parent = from [t, a] in linked, where: fragment("(?, ?) IS DISTINCT FROM ('activity', ?)", t.parent_type, t.parent_id, a.id)
    wrong_thread = from [t, a] in sources, where: fragment("? IS DISTINCT FROM ?", a.comment_thread_id, t.id)
    shared_thread = from [t, a] in sources, join: other in "activities", on: other.comment_thread_id == t.id and other.id != a.id

    reject_thread!(wrong_parent, "thread belongs to a different parent")
    reject_thread!(wrong_thread, "creation activity points to a different thread")
    reject_thread!(shared_thread, "another activity references the thread")
  end

  defp validate_sources!(sources) do
    conflicting_uuid = from t in sources, join: m in "messages", on: m.id == t.id
    shared_list = from t in sources, join: other in Thread, on: other.subscription_list_id == t.subscription_list_id and other.id != t.id

    conflicting_ref =
      from [t, a] in sources,
        where: not is_nil(a.content["discussion_id"]) and fragment("?->>'discussion_id' != ?::text", a.content, t.id)

    other_creation =
      from [t, a] in sources,
        join: other in "activities",
        on: other.action == "goal_discussion_creation" and other.id != a.id and fragment("?->>'discussion_id' = ?::text", other.content, t.id)

    reject_thread!(conflicting_uuid, "a message with that UUID already exists")
    reject_thread!(shared_list, "another thread shares its subscription list")
    reject_thread!(conflicting_ref, "creation activity already references another discussion")
    reject_thread!(other_creation, "another creation activity claims the discussion ID")
    reject_thread!(from([_t, a] in sources, where: is_nil(a.author_id)), "creation activity has no author")
  end

  defp reject_thread!(query, reason) do
    if id = Repo.one(from t in query, select: t.id, limit: 1) do
      raise "Cannot migrate goal discussion #{id}: #{reason}"
    end
  end

  defp copy_messages!(sources, expected) do
    messages =
      from [t, a] in sources,
        join: g in "goals",
        on: fragment("?->>'goal_id' = ?::text", a.content, g.id),
        select: %{
          id: t.id,
          goal_id: g.id,
          author_id: a.author_id,
          subscription_list_id: t.subscription_list_id,
          title: fragment("CASE WHEN btrim(?, ?) <> '' THEN ? ELSE to_char(?, 'YYYY-MM-DD') END", t.title, ^@whitespace, t.title, t.inserted_at),
          body: t.message,
          state: "published",
          published_at: a.inserted_at,
          inserted_at: t.inserted_at,
          updated_at: t.updated_at
        }

    {inserted, _} = Repo.insert_all("messages", messages)
    ensure_count!("messages with an owning goal", expected, inserted)
  end

  defp move_direct_targets!(table, ids) do
    targets = from r in table, where: r.entity_id in subquery(ids)
    {moved, _} = Repo.update_all(from(r in targets, where: r.entity_type == "comment_thread"), set: [entity_type: "message"])
    count = Repo.aggregate(from(r in targets, where: r.entity_type == "message"), :count)
    ensure_count!(table, moved, count)
  end

  defp move_subscriptions!(sources, expected) do
    lists = from l in "subscription_lists", join: t in subquery(sources), on: l.id == t.subscription_list_id and l.parent_id == t.id
    old_lists = from l in lists, where: l.parent_type == "comment_thread"
    new_lists = from l in lists, where: l.parent_type == "message"
    members = count_members(old_lists)

    {moved, _} = Repo.update_all(old_lists, set: [parent_type: "message"])
    ensure_count!("discussion-owned subscription lists", expected, moved)
    ensure_count!("subscription memberships", members, count_members(new_lists))
  end

  defp count_members(lists) do
    ids = from l in lists, select: l.id
    Repo.aggregate(from(s in "subscriptions", where: s.subscription_list_id in subquery(ids)), :count)
  end

  defp detach_activities!(ids, expected) do
    linked = from a in "activities", where: a.comment_thread_id in subquery(ids)

    update =
      from a in linked,
        update: [
          set: [
            content: fragment("jsonb_set(?, '{discussion_id}', to_jsonb(?))", a.content, a.comment_thread_id),
            comment_thread_id: nil
          ]
        ]

    {updated, _} = Repo.update_all(update, [])
    ensure_count!("creation activity references", expected, updated)
    ensure_count!("remaining activity foreign keys", 0, Repo.aggregate(linked, :count))
  end

  defp migrate_edit_references!(creations) do
    edits =
      from e in "activities",
        join: c in ^creations,
        on: fragment("?->>'activity_id' = ?::text", e.content, c.id),
        where: e.action == "goal_discussion_editing" and not is_nil(c.content["discussion_id"]),
        update: [set: [content: fragment("jsonb_set(? - 'activity_id'::text, '{discussion_id}', ?->'discussion_id')", e.content, c.content)]]

    Repo.update_all(edits, [])
  end

  defp ensure_count!(_label, expected, expected), do: :ok
  defp ensure_count!(label, expected, actual), do: raise("Goal discussion migration expected #{expected} #{label}, found #{actual}")
end
