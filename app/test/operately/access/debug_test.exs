defmodule Operately.Access.DebugTest do
  use Operately.DataCase

  import ExUnit.CaptureIO

  alias Operately.Access
  alias Operately.Access.Binding
  alias Operately.Access.Debug
  alias Operately.Support.Factory
  alias Operately.Support.QueryCounter

  @sources ~w(access_contexts access_bindings access_groups companies groups people)

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_project(:project, :space)
  end

  test "the SELECT count stays constant as bindings are added", ctx do
    {_, initial_count} = show_bindings_and_count_selects(ctx.project)
    context = Access.get_context!(project_id: ctx.project.id)

    people =
      for member <- [:member_one, :member_two, :member_three] do
        person = Factory.add_company_member(ctx, member)[member]
        {:ok, _binding} = Access.bind_person(context, person.id, Binding.view_access())
        person
      end

    {output, expanded_count} = show_bindings_and_count_selects(ctx.project)

    assert expanded_count == initial_count

    for person <- people do
      assert output =~ "#{person.full_name} (#{person.email})"
    end
  end

  test "a binding to a missing space raises Ecto.NoResultsError", ctx do
    project = ctx.project |> Repo.reload!() |> Repo.preload(access_context: [bindings: :group])
    context = project.access_context
    binding = Enum.find(context.bindings, &(&1.group.group_id == ctx.space.id))

    # Space deletion cascades to access groups, so simulate the missing target in memory.
    group = %{binding.group | group_id: Ecto.UUID.generate()}
    project = %{project | access_context: %{context | bindings: [%{binding | group: group}]}}

    capture_io(fn ->
      assert_raise Ecto.NoResultsError, fn -> Debug.show_bindings(project) end
    end)
  end

  defp show_bindings_and_count_selects(project) do
    project = Repo.reload!(project)

    {output, selects} =
      QueryCounter.count_selects(@sources, fn ->
        capture_io(fn -> Debug.show_bindings(project) end)
      end)

    {output, Enum.sum(Map.values(selects))}
  end
end
