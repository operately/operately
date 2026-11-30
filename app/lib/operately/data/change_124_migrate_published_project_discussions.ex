defmodule Operately.Data.Change124MigratePublishedProjectDiscussions do
  @moduledoc """
  Moves published project threads to messages while legacy writers and workers are stopped.
  The thread UUID remains the discussion ID throughout the cutover.
  """

  import Ecto.Query
  alias Operately.Repo

  # Unicode White_Space characters, independent of the database locale.
  @whitespace "\t\n\v\f\r \u0085\u00A0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200A\u2028\u2029\u202F\u205F\u3000"

  defmodule Thread do
    use Operately.Schema

    schema "comment_threads" do
      field :parent_type, :string
      field :parent_id, :binary_id
      field :author_id, :binary_id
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
    threads = source_threads()
    ids = from t in threads, select: t.id
    thread_count = Repo.aggregate(threads, :count)

    validate_sources!(threads)
    discussions = with_creation_activity(threads)
    validate_creation_activities!(discussions)
    copy_messages!(discussions, thread_count)
    move_direct_targets!("comments", ids)
    move_direct_targets!("reactions", ids)
    move_subscription_lists!(threads, thread_count)

    # Deleting a thread while an activity still references it would delete its notifications too.
    linked_activities = from a in "activities", where: a.comment_thread_id in subquery(ids)
    Repo.update_all(linked_activities, set: [comment_thread_id: nil])
    ensure_count!("remaining activity foreign keys", 0, Repo.aggregate(linked_activities, :count))

    enqueue_search_refreshes!(ids)

    {deleted, _} = Repo.delete_all(threads)
    ensure_count!("deleted threads", thread_count, deleted)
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

  defp source_threads do
    # Deleting a space could leave threads behind after the database deleted their project.
    projects = from p in "projects", select: p.id
    from t in Thread, where: t.parent_type == "project" and t.parent_id in subquery(projects)
  end

  defp validate_sources!(threads) do
    missing_author = from t in threads, where: is_nil(t.author_id)

    conflicting_ids = from t in threads, join: m in "messages", on: m.id == t.id

    shared_lists =
      from t in threads, join: other in Thread, on: other.subscription_list_id == t.subscription_list_id and other.id != t.id

    # Only a creation activity owns a project thread. Other events refer to it in their content.
    unexpected_links =
      from t in threads,
        join: a in "activities",
        on: a.comment_thread_id == t.id,
        where: coalesce(a.action, "") != "project_discussion_submitted" or fragment("?->>'discussion_id' IS DISTINCT FROM ?::text", a.content, t.id)

    reject_thread!(missing_author, "missing author")
    reject_thread!(conflicting_ids, "a message with that UUID already exists")
    reject_thread!(shared_lists, "another thread shares its subscription list")
    reject_thread!(unexpected_links, "unexpected activity linked to the thread")
  end

  defp with_creation_activity(threads) do
    from t in threads,
      left_join: a in "activities",
      on: a.action == "project_discussion_submitted" and fragment("?->>'discussion_id'", a.content) == type(t.id, :string)
  end

  defp validate_creation_activities!(discussions) do
    mismatched =
      from [t, a] in discussions,
        where: not is_nil(a.id),
        where: (not is_nil(a.comment_thread_id) and a.comment_thread_id != t.id) or fragment("?->>'project_id' IS DISTINCT FROM ?::text", a.content, t.parent_id)

    duplicates = from [t, a] in discussions, group_by: t.id, having: count(a.id) > 1

    reject_thread!(mismatched, "creation activity points to a different thread or project")
    reject_thread!(duplicates, "multiple creation activities")
  end

  defp reject_thread!(query, reason) do
    if id = Repo.one(from t in query, select: t.id, limit: 1) do
      raise "Cannot migrate project discussion #{id}: #{reason}"
    end
  end

  defp copy_messages!(discussions, expected_count) do
    messages =
      from [t, a] in discussions,
        select: %{
          id: t.id,
          project_id: t.parent_id,
          author_id: t.author_id,
          subscription_list_id: t.subscription_list_id,
          title: fragment("CASE WHEN btrim(?, ?) <> '' THEN ? ELSE to_char(?, 'YYYY-MM-DD') END", t.title, ^@whitespace, t.title, t.inserted_at),
          body: t.message,
          state: "published",
          published_at: coalesce(a.inserted_at, t.inserted_at),
          inserted_at: t.inserted_at,
          updated_at: t.updated_at
        }

    {inserted, _} = Repo.insert_all("messages", messages)
    ensure_count!("copied messages", expected_count, inserted)
  end

  defp move_direct_targets!(table, ids) do
    targets = from r in table, where: r.entity_id in subquery(ids)
    old_targets = from r in targets, where: r.entity_type == "comment_thread"
    new_targets = from r in targets, where: r.entity_type == "message"

    {moved, _} = Repo.update_all(old_targets, set: [entity_type: "message"])
    ensure_count!(table, moved, Repo.aggregate(new_targets, :count))
  end

  defp move_subscription_lists!(threads, thread_count) do
    lists =
      from l in "subscription_lists",
        join: t in subquery(threads),
        on: l.id == t.subscription_list_id and l.parent_id == t.id

    old_lists = from l in lists, where: l.parent_type == "comment_thread"
    new_lists = from l in lists, where: l.parent_type == "message"
    members = count_subscriptions(old_lists)

    {moved, _} = Repo.update_all(old_lists, set: [parent_type: "message"])
    ensure_count!("discussion-owned subscription lists", thread_count, moved)
    ensure_count!("subscription memberships", members, count_subscriptions(new_lists))
  end

  defp count_subscriptions(lists) do
    ids = from l in lists, select: l.id
    Repo.aggregate(from(s in "subscriptions", where: s.subscription_list_id in subquery(ids)), :count)
  end

  defp ensure_count!(_label, expected, expected), do: :ok

  defp ensure_count!(label, expected, actual) do
    raise "Project discussion migration expected #{expected} #{label}, found #{actual}"
  end
end
