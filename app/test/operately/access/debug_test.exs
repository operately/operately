defmodule Operately.Access.DebugTest do
  use Operately.DataCase

  import ExUnit.CaptureIO

  alias Operately.Access
  alias Operately.Access.Binding
  alias Operately.Access.Context
  alias Operately.Access.Debug
  alias Operately.Access.Group, as: AccessGroup
  alias Operately.Companies.Company
  alias Operately.Groups.Group, as: Space
  alias Operately.People.Person
  alias Operately.Support.Factory
  alias Operately.Support.QueryCounter

  @sources ~w(access_contexts access_bindings access_groups companies groups people)

  setup ctx, do: Factory.setup(ctx)

  test "reads bindings and their targets in constant queries as the binding count grows", ctx do
    small = diagnostic_resource(ctx, 1)
    large = diagnostic_resource(ctx, 3)

    reads =
      for resource <- [small, large] do
        resource = Repo.reload!(resource)
        binding_count = resource |> Repo.preload(access_context: :bindings) |> then(&length(&1.access_context.bindings))

        {output, selects} =
          QueryCounter.count_selects(@sources, fn ->
            capture_io(fn -> assert Debug.show_bindings(resource) == List.duplicate(:ok, binding_count) end)
          end)

        assert output =~ "Bindings for #{inspect(resource.__struct__)} id=#{resource.id}:\n"
        assert length(String.split(output, "\n", trim: true)) == binding_count + 1
        assert Enum.sum(Map.values(selects)) <= 6
        {binding_count, selects}
      end

    [{small_count, small_selects}, {large_count, large_selects}] = reads
    assert large_count == small_count + 6
    assert small_selects == large_selects
    assert small_selects == Map.new(@sources, &{&1, 1})
  end

  test "renders ordered rows with every level label and optional person tags", ctx do
    ctx = ctx |> Factory.add_space(:space, name: "Design") |> Factory.add_company_member(:member, name: "Alex Smith")

    bindings = [
      loaded_binding(%AccessGroup{company_id: ctx.company.id, company: ctx.company}, 10),
      loaded_binding(%AccessGroup{group_id: ctx.space.id, group: ctx.space}, 40),
      loaded_binding(%AccessGroup{person_id: ctx.member.id, person: ctx.member}, 55, :champion),
      loaded_binding(%AccessGroup{person_id: ctx.member.id, person: ctx.member}, 70, :reviewer),
      loaded_binding(%AccessGroup{company_id: ctx.company.id, company: ctx.company}, 100),
      loaded_binding(%AccessGroup{person_id: ctx.member.id, person: ctx.member}, 90)
    ]

    resource = loaded_resource(ctx.company, bindings)

    {output, selects} = QueryCounter.count_selects(@sources, fn -> capture_io(fn -> assert Debug.show_bindings(resource) == List.duplicate(:ok, 6) end) end)

    assert selects == %{}

    expected_lines = [
      "",
      "Bindings for Operately.Companies.Company id=#{ctx.company.id}:",
      "- view     - #{ctx.company.name} (#{ctx.company.id})",
      "- comment  - #{ctx.space.name} (#{ctx.space.id})",
      "- contrib  - #{ctx.member.full_name} (#{ctx.member.email}) tag=champion",
      "- edit     - #{ctx.member.full_name} (#{ctx.member.email}) tag=reviewer",
      "- full     - #{ctx.company.name} (#{ctx.company.id})",
      "- unknown 90 - #{ctx.member.full_name} (#{ctx.member.email}) "
    ]

    assert output == Enum.join(expected_lines, "\n") <> "\n"
  end

  test "uses company before space and space before person", ctx do
    ctx = ctx |> Factory.add_space(:space) |> Factory.add_company_member(:member)

    bindings = [
      loaded_binding(%AccessGroup{company_id: ctx.company.id, company: ctx.company, group_id: ctx.space.id, group: ctx.space, person_id: ctx.member.id, person: ctx.member}, 10),
      loaded_binding(%AccessGroup{group_id: ctx.space.id, group: ctx.space, person_id: ctx.member.id, person: ctx.member}, 10)
    ]

    output = capture_io(fn -> assert Debug.show_bindings(loaded_resource(ctx.company, bindings)) == [:ok, :ok] end)

    assert output =~ "- view     - #{ctx.company.name} (#{ctx.company.id})\n"
    assert output =~ "- view     - #{ctx.space.name} (#{ctx.space.id})\n"
    refute output =~ ctx.member.email
  end

  test "raises for a missing selected target after printing preceding rows", ctx do
    ctx = ctx |> Factory.add_space(:space) |> Factory.add_company_member(:member)
    valid = loaded_binding(%AccessGroup{company_id: ctx.company.id, company: ctx.company}, 10)

    for {missing_group, schema} <- [
          {%AccessGroup{company_id: Ecto.UUID.generate(), company: nil, group_id: ctx.space.id, group: ctx.space, person_id: ctx.member.id, person: ctx.member}, Company},
          {%AccessGroup{group_id: Ecto.UUID.generate(), group: nil, person_id: ctx.member.id, person: ctx.member}, Space},
          {%AccessGroup{person_id: Ecto.UUID.generate(), person: nil}, Person}
        ] do
      resource = loaded_resource(ctx.company, [valid, loaded_binding(missing_group, 10)])

      {output, selects} =
        QueryCounter.count_selects(@sources, fn ->
          capture_io(fn ->
            assert_raise Ecto.NoResultsError, ~r/#{inspect(schema)}/, fn -> Debug.show_bindings(resource) end
          end)
        end)

      assert selects == %{}
      assert output =~ "- view     - #{ctx.company.name} (#{ctx.company.id})\n"
    end
  end

  test "raises for an absent access group or unsupported group shape", ctx do
    for group <- [nil, %AccessGroup{}] do
      resource = loaded_resource(ctx.company, [loaded_binding(group, 10)])

      assert_raise FunctionClauseError, fn ->
        capture_io(fn -> Debug.show_bindings(resource) end)
      end
    end
  end

  test "empty bindings print only the header and return an empty list", ctx do
    resource = loaded_resource(ctx.company, [])

    {output, selects} = QueryCounter.count_selects(@sources, fn -> capture_io(fn -> assert Debug.show_bindings(resource) == [] end) end)

    assert selects == %{}
    assert output == "\nBindings for Operately.Companies.Company id=#{ctx.company.id}:\n"
  end

  defp diagnostic_resource(ctx, count) do
    project_name = String.to_atom("debug_project_#{count}")
    ctx = ctx |> Factory.add_space(String.to_atom("debug_space_#{count}")) |> Factory.add_project(project_name, String.to_atom("debug_space_#{count}"))
    resource = Map.fetch!(ctx, project_name)
    context = Repo.preload(resource, :access_context).access_context

    Enum.each(1..count, fn index ->
      company_name = String.to_atom("debug_company_#{count}_#{index}")
      space_name = String.to_atom("debug_target_space_#{count}_#{index}")
      person_name = String.to_atom("debug_person_#{count}_#{index}")

      ctx =
        ctx
        |> Factory.add_company(company_name, ctx.account, name: "Company #{count} #{index}")
        |> Factory.add_space(space_name, name: "Space #{count} #{index}")
        |> Factory.add_company_member(person_name, name: "Person #{count} #{index}")

      for attrs <- [
            %{company_id: ctx[company_name].id},
            %{group_id: ctx[space_name].id},
            %{person_id: ctx[person_name].id}
          ] do
        group = find_or_create_group(attrs)
        {:ok, _binding} = Access.create_binding(%{context_id: context.id, group_id: group.id, access_level: 10})
      end
    end)

    resource
  end

  defp find_or_create_group(%{person_id: person_id}), do: Access.get_group(person_id: person_id)

  defp find_or_create_group(attrs) do
    {:ok, group} = Access.create_group(attrs)
    group
  end

  defp loaded_resource(company, bindings) do
    context_id = Ecto.UUID.generate()
    bindings = Enum.map(bindings, &%{&1 | context_id: context_id})
    %{company | access_context: %Context{id: context_id, company_id: company.id, bindings: bindings}}
  end

  defp loaded_binding(group, level, tag \\ nil) do
    group_id = Ecto.UUID.generate()
    group = if group, do: %{group | id: group_id}, else: nil
    %Binding{access_level: level, group_id: group_id, group: group, tag: tag}
  end
end
