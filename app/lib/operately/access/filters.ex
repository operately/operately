defmodule Operately.Access.Filters do
  import Ecto.Query, only: [from: 2, subquery: 1]

  alias Operately.Repo
  alias Operately.Access.Binding

  def filter_by_view_access(query, person_id, opts \\ []) do
    query
    |> join_context(opts)
    |> filter(person_id, Binding.view_access())
  end

  def filter_by_comment_access(query, person_id, opts \\ []) do
    query
    |> join_context(opts)
    |> filter(person_id, Binding.comment_access())
  end

  def filter_by_edit_access(query, person_id, opts \\ []) do
    query
    |> join_context(opts)
    |> filter(person_id, Binding.edit_access())
  end

  def filter_by_admin_access(query, person_id, opts \\ []) do
    query
    |> join_context(opts)
    |> filter(person_id, Binding.admin_access())
  end

  def filter_by_full_access(query, person_id, opts \\ []) do
    query
    |> join_context(opts)
    |> filter(person_id, Binding.full_access())
  end

  def filter_by_access(query, person_id, access_level, opts \\ []) do
    access_level = if is_atom(access_level), do: Binding.from_atom(access_level), else: access_level

    query
    |> join_context(opts)
    |> filter(person_id, access_level)
  end

  def forbidden_or_not_found(query, person_id, opts \\ []) do
    query = filter_by_view_access(query, person_id, opts)

    if Repo.exists?(query) do
      {:error, :forbidden}
    else
      {:error, :not_found}
    end
  end

  defp filter(query, person_id, access_level) do
    permissions = from b in Binding,
      join: g in assoc(b, :group),
      join: m in assoc(g, :memberships),
      join: p in assoc(m, :person),
      where: b.context_id == parent_as(:context).id,
      where: m.person_id == ^person_id and b.access_level >= ^access_level,
      where: is_nil(p.suspended_at),
      select: 1

    from item in query, where: exists(subquery(permissions))
  end

  defp join_context(query, use_joined_context: true), do: query

  defp join_context(query, join_parent: parent, named_binding: name) do
    from([{^name, item}] in query,
      join: p in assoc(item, ^parent),
      join: c in assoc(p, :access_context), as: :context
    )
  end
  defp join_context(query, join_parent: parent) do
    from(item in query,
      join: p in assoc(item, ^parent),
      join: c in assoc(p, :access_context), as: :context
    )
  end
  defp join_context(query, named_binding: name) do
    from([{^name, item}] in query,
      join: c in assoc(item, :access_context), as: :context
    )
  end
  defp join_context(query, _) do
    from(item in query, join: c in assoc(item, :access_context), as: :context)
  end
end
