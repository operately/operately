defmodule Operately.Operations.CompanyAdminAdding do
  import Ecto.Query, only: [from: 2]

  alias Ecto.Multi
  alias Operately.{Repo, Access, Activities}
  alias Operately.Access.Binding
  alias Operately.People.Person

  @type id :: binary()

  def run(author, id) when is_binary(id), do: run(author, [id])

  def run(author, ids) when is_list(ids) do
    Multi.new()
    |> Multi.put(:author, author)
    |> Multi.put(:context, Access.get_context!(company_id: author.company_id))
    |> Multi.run(:people_by_id, fn repo, _ -> {:ok, load_people_by_id(repo, ids)} end)
    |> add_admins(ids)
    |> insert_activity(author)
    |> Repo.transaction()
  end

  defp load_people_by_id(_repo, []), do: %{}

  defp load_people_by_id(repo, ids) do
    from(person in Person, where: person.id in ^ids)
    |> repo.all()
    |> Map.new(&{&1.id, &1})
  end

  defp add_admins(multi, ids) do
    Enum.reduce(ids, multi, fn id, multi ->
      Multi.run(multi, "person_#{id}", fn _, ctx ->
        person = fetch_person!(ctx.people_by_id, id)
        {:ok, _} = Access.bind(ctx.context, person_id: id, level: Binding.admin_access())
        {:ok, person}
      end)
    end)
  end

  defp fetch_person!(people_by_id, id) do
    case Map.fetch(people_by_id, Ecto.UUID.cast!(id)) do
      {:ok, person} -> person
      :error -> raise Ecto.NoResultsError, queryable: from(person in Person, where: person.id == ^id)
    end
  end

  defp insert_activity(multi, admin) do
    Activities.insert_sync(multi, admin.id, :company_admin_added, fn changes ->
      %{
        company_id: admin.company_id,
        people: serialize_people(changes),
      }
    end)
  end

  defp serialize_people(changes) do
    changes
    |> Enum.filter(fn {key, _} -> is_binary(key) && String.starts_with?(key, "person_") end)
    |> Enum.map(fn {_, person} -> %{
      id: person.id,
      email: person.email,
      full_name: person.full_name,
    } end)
  end
end
