defmodule Operately.Access.Debug do
  def show_bindings(resource) do
    context = Operately.Repo.preload(resource, [:access_context]).access_context
    bindings = Operately.Repo.preload(context, [:bindings]).bindings

    IO.puts("")
    IO.puts("Bindings for #{inspect(resource.__struct__)} id=#{resource.id}:")

    bindings
    |> Operately.Repo.preload([group: [:company, :group, :person]], in_parallel: false)
    |> Enum.map(fn binding -> show_binding(binding) end)
  end

  defp show_binding(binding) do
    show_group(binding, binding.group)
  end

  defp show_group(binding, %Operately.Access.Group{company_id: company_id} = group) when company_id != nil do
    company = required_record!(group.company, Operately.Companies.Company)
    IO.puts("- #{show_level(binding)} - #{company.name} (#{company.id})")
  end

  defp show_group(binding, %Operately.Access.Group{group_id: space_id} = group) when space_id != nil do
    space = required_record!(group.group, Operately.Groups.Group)
    IO.puts("- #{show_level(binding)} - #{space.name} (#{space.id})")
  end

  defp show_group(binding, %Operately.Access.Group{person_id: person_id} = group) when person_id != nil do
    person = required_record!(group.person, Operately.People.Person)
    IO.puts("- #{show_level(binding)} - #{person.full_name} (#{person.email}) #{show_tag(binding)}")
  end

  defp required_record!(nil, schema), do: raise(Ecto.NoResultsError, queryable: schema)
  defp required_record!(record, _schema), do: record

  defp show_level(binding) do
    case binding.access_level do
      10 -> "view    "
      40 -> "comment "
      55 -> "contrib "
      70 -> "edit    "
      100 -> "full    "
      other -> "unknown #{other}"
    end
  end

  defp show_tag(binding) do
    case binding.tag do
      nil -> ""
      tag -> "tag=#{tag}"
    end
  end
end
