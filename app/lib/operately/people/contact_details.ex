defmodule Operately.People.ContactDetails do
  alias Operately.People
  alias Operately.People.Person
  alias Operately.Repo

  import Ecto.Changeset

  def visible_methods(%Person{company_id: company_id} = owner, %Person{company_id: company_id} = viewer) do
    if Person.active?(viewer) do
      Enum.filter(owner.contact_methods, &visible?(&1, owner, viewer))
    else
      []
    end
  end

  def visible_methods(_, _), do: []

  defp visible?(_, %{id: id}, %{id: id}), do: true
  defp visible?(%{visibility: :company}, _, %{type: type}), do: type == :human
  defp visible?(%{visibility: :selected_people, viewer_ids: ids}, _, viewer), do: viewer.id in ids

  def replace(%Person{} = owner, revision, methods) do
    Repo.transact(fn ->
      with {:ok, owner} <- Repo.Locking.lock_for_update(Repo, owner),
           :ok <- authorize_update(owner, revision),
           :ok <- validate_method_ids(methods, owner.contact_methods),
           :ok <- validate_new_viewers(methods, owner) do
        owner
        |> cast(%{contact_methods: methods}, [])
        |> cast_embed(:contact_methods)
        |> put_change(:contact_details_revision, revision + 1)
        |> Repo.update()
      end
    end)
  end

  defp authorize_update(owner, revision) do
    cond do
      not Person.active?(owner) -> {:error, :forbidden}
      owner.contact_details_revision != revision -> {:error, :stale_revision}
      true -> :ok
    end
  end

  defp validate_method_ids(methods, existing_methods) do
    ids = Enum.flat_map(methods, fn method -> List.wrap(method[:id]) end)
    existing_ids = MapSet.new(existing_methods, & &1.id)

    if Enum.uniq(ids) == ids and Enum.all?(ids, &MapSet.member?(existing_ids, &1)) do
      :ok
    else
      {:error, :invalid_contact_method}
    end
  end

  defp validate_new_viewers(methods, owner) do
    old_viewers = Map.new(owner.contact_methods, &{&1.id, &1.viewer_ids})

    new_viewers =
      for method <- methods,
          method[:visibility] != :company,
          viewer_id <- Map.get(method, :viewer_ids, []),
          viewer_id not in Map.get(old_viewers, method[:id], []),
          do: viewer_id

    cond do
      new_viewers == [] -> :ok
      owner.id in new_viewers -> {:error, :invalid_contact_method}
      true -> People.validate_active_company_members(owner.company_id, new_viewers)
    end
  end
end
