defmodule Operately.Data.Change050CreateBindingsBetweenPeopleAndCompanySpaceTest do
  use Operately.DataCase

  alias Operately.{Access, Companies}
  alias Operately.Data.Change050CreateBindingsBetweenPeopleAndCompanySpace, as: Migration
  alias Operately.Support.QueryCounter

  setup ctx, do: Factory.setup(ctx)

  #
  # In both tests, the migration is run more than once to make
  # it doesn't create a second binding and membership for people
  # who already have them.
  # If it creates a second binding, Access.get_binding/1 and
  # Access.get_group_membership/1 will throw an error.
  #

  test "Creates bindings between people and company space", ctx do
    ctx = add_members_without_bindings(ctx)
    context = company_space_context(ctx.company)

    [ctx.bob, ctx.mike, ctx.emily]
    |> Enum.each(fn p ->
      group = Access.get_group!(person_id: p.id)
      refute Access.get_binding(context_id: context.id, group_id: group.id)
    end)

    Migration.run()
    assert_bindings_created(ctx, context)

    Migration.run()
    assert_bindings_created(ctx, context)
  end

  test "Creates memberships between people and company space", ctx do
    ctx = add_members_without_bindings(ctx)
    space = Companies.get_company_space!(ctx.company.id)
    group = Access.get_group!(group_id: space.id, tag: :standard)

    [ctx.bob, ctx.mike, ctx.emily]
    |> Enum.each(fn p ->
      refute Access.get_group_membership(group_id: group.id, person_id: p.id)
    end)

    Migration.run()
    assert_memberships_created(ctx, group)

    Migration.run()
    assert_memberships_created(ctx, group)
  end

  test "binding SELECT counts stay constant from one to twenty active people", ctx do
    context = company_space_context(ctx.company)
    delete_binding!(context, ctx.creator)

    single_person_selects = count_binding_selects()
    creator_binding = binding!(context, ctx.creator)
    assert creator_binding.access_level == 70

    ctx =
      ctx
      |> Factory.add_company_member(:missing_binding_member)
      |> Factory.add_company_member(:other_context_member)
      |> Factory.add_company_member(:suspended_member)
      |> Factory.suspend_company_member(:suspended_member)
      |> Factory.add_space(:other_space)

    members_with_bindings =
      for number <- 1..17 do
        Factory.add_company_member(ctx, :member, name: "Member #{number}").member
      end

    missing_binding_members = [ctx.missing_binding_member, ctx.other_context_member]
    Enum.each(missing_binding_members ++ [ctx.suspended_member], &delete_binding!(context, &1))

    {:ok, _} = Access.update_binding(creator_binding, %{access_level: Access.Binding.view_access()})
    existing_bindings = Enum.map([ctx.creator | members_with_bindings], &binding!(context, &1))

    other_context = Access.get_context!(group_id: ctx.other_space.id)
    other_group = Access.get_group!(person_id: ctx.other_context_member.id)

    {:ok, other_binding} =
      Access.create_binding(%{group_id: other_group.id, context_id: other_context.id, access_level: Access.Binding.comment_access()})

    twenty_person_selects = count_binding_selects()

    assert single_person_selects == twenty_person_selects
    assert twenty_person_selects == %{"access_groups" => 2}

    for person <- missing_binding_members do
      assert binding!(context, person).access_level == 70
    end

    for binding <- existing_bindings do
      assert Access.get_binding!(context_id: context.id, group_id: binding.group_id) == binding
    end

    assert Access.get_binding!(context_id: other_context.id, group_id: other_group.id) == other_binding
    suspended_group = Access.get_group!(person_id: ctx.suspended_member.id)
    refute Access.get_binding(context_id: context.id, group_id: suspended_group.id)
  end

  test "a missing personal access group leaves no partial backfill writes", ctx do
    ctx = Factory.add_company_member(ctx, :member_without_group)
    context = company_space_context(ctx.company)
    deleted_binding = delete_binding!(context, ctx.creator)
    personal_group = Access.get_group!(person_id: ctx.member_without_group.id)
    {:ok, _} = Access.update_group(personal_group, %{person_id: nil})

    assert_raise Ecto.NoResultsError, &Migration.run/0

    refute Access.get_binding(context_id: context.id, group_id: deleted_binding.group_id)
    space_group = Access.get_group!(group_id: context.group_id, tag: :standard)
    refute Access.get_group_membership(group_id: space_group.id, person_id: ctx.member_without_group.id)
  end

  test "binding inserts roll back when the membership backfill raises", ctx do
    context = company_space_context(ctx.company)
    deleted_binding = delete_binding!(context, ctx.creator)
    space_group = Access.get_group!(group_id: context.group_id, tag: :standard)
    {:ok, _} = Access.update_group(space_group, %{tag: nil})

    assert_raise Ecto.NoResultsError, &Migration.run/0

    refute Access.get_binding(context_id: context.id, group_id: deleted_binding.group_id)
  end

  test "duplicate bindings in the company-space context raise", ctx do
    context = company_space_context(ctx.company)
    binding = binding!(context, ctx.creator)
    {:ok, _} = Access.create_binding(%{group_id: binding.group_id, context_id: context.id, access_level: binding.access_level})

    assert_raise Ecto.MultipleResultsError, &Migration.run/0
  end

  #
  # Helpers
  #

  defp assert_bindings_created(ctx, context) do
    [ctx.bob, ctx.mike, ctx.emily]
    |> Enum.each(fn p ->
      group = Access.get_group!(person_id: p.id)
      assert Access.get_binding(context_id: context.id, group_id: group.id, access_level: Access.Binding.edit_access())
    end)
  end

  defp assert_memberships_created(ctx, group) do
    [ctx.bob, ctx.mike, ctx.emily]
    |> Enum.each(fn p ->
      assert Access.get_group_membership(group_id: group.id, person_id: p.id)
    end)
  end

  defp add_members_without_bindings(ctx) do
    ctx =
      ctx
      |> Factory.add_company_member(:bob)
      |> Factory.add_company_member(:mike)
      |> Factory.add_company_member(:emily)

    context = company_space_context(ctx.company)
    Enum.each([ctx.bob, ctx.mike, ctx.emily], &delete_binding!(context, &1))

    ctx
  end

  defp company_space_context(company) do
    space = Companies.get_company_space!(company.id)
    Access.get_context!(group_id: space.id)
  end

  defp binding!(context, person) do
    group = Access.get_group!(person_id: person.id)
    Access.get_binding!(context_id: context.id, group_id: group.id)
  end

  defp delete_binding!(context, person), do: Repo.delete!(binding!(context, person))

  defp count_binding_selects do
    {{:ok, :ok}, selects} = QueryCounter.count_selects(["access_groups", "access_bindings"], &Migration.run/0)
    selects
  end
end
