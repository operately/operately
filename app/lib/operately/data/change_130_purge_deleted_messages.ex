defmodule Operately.Data.Change130PurgeDeletedMessages do
  import Ecto.Query
  alias Operately.Repo

  defmodule Message do
    use Operately.Schema

    schema "messages" do
      field :deleted_at, :utc_datetime_usec
    end
  end

  def run do
    deleted = from m in Message, where: not is_nil(m.deleted_at), select: m.id
    replies = from c in "comments", where: c.entity_type == "message" and c.entity_id in subquery(deleted), select: c.id

    Repo.delete_all(
      from r in "reactions",
        where: r.entity_type == "message" and r.entity_id in subquery(deleted),
        or_where: r.entity_type == "comment" and r.entity_id in subquery(replies)
    )

    Repo.delete_all(exclude(replies, :select))
    Repo.delete_all(from e in "search_entries", where: e.source_type == "discussion" and e.source_id in subquery(deleted))
    Repo.delete_all(from l in "subscription_lists", where: l.parent_type == "message" and l.parent_id in subquery(deleted))
    Repo.delete_all(exclude(deleted, :select))
  end
end
