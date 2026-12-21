defmodule Operately.Operations.GroupMemberRemovingTest do
  use Operately.DataCase

  import Operately.CompaniesFixtures
  import Operately.PeopleFixtures
  import Operately.GroupsFixtures

  alias Operately.Groups
  alias Operately.Access
  alias Operately.Access.Binding
  alias Operately.Activities.Activity
  alias Operately.Operations.GroupMemberRemoving
  alias Operately.Support.{Factory, QueryCounter}

  setup do
    company = company_fixture()
    creator = person_fixture_with_account(%{company_id: company.id})
    group = group_fixture(creator)

    member = person_fixture_with_account(%{company_id: company.id})

    Groups.add_members(creator, group.id, [%{
      id: member.id,
      access_level: Binding.comment_access(),
    }])

    {:ok, company: company, creator: creator, group: group, member: member}
  end

  test "GroupMemberRemoving operation removes member from group", ctx do
    assert Groups.is_member?(ctx.group, ctx.member)

    Operately.Operations.GroupMemberRemoving.run(ctx.creator, ctx.group, ctx.member.id)

    refute Groups.is_member?(ctx.group, ctx.member)
  end

  test "GroupMemberRemoving operation deletes access memberships and bindings", ctx do
    access_group = Access.get_group!(group_id: ctx.group.id, tag: :standard)
    access_context = Access.get_context!(group_id: ctx.group.id)
    person_access_group = Access.get_group!(person_id: ctx.member.id)

    assert Access.get_group_membership(group_id: access_group.id, person_id: ctx.member.id)
    assert Access.get_binding(context_id: access_context.id, group_id: person_access_group.id)

    Operately.Operations.GroupMemberRemoving.run(ctx.creator, ctx.group, ctx.member.id)

    refute Access.get_group_membership(group_id: access_group.id, person_id: ctx.member.id)
    refute Access.get_binding(context_id: access_context.id, group_id: person_access_group.id)
  end

  test "GroupMemberRemoving looks up memberships in one SELECT regardless of access group count", ctx do
    ctx =
      ctx
      |> Factory.add_space(:single_group_space)
      |> Factory.add_space(:other_space)

    single_full_access = Access.get_group!(group_id: ctx.single_group_space.id, tag: :full_access)
    creator_membership = Access.get_group_membership!(group_id: single_full_access.id, person_id: ctx.creator.id)
    assert {:ok, _} = Access.delete_group_membership(creator_membership)
    assert {:ok, _} = Access.delete_group(single_full_access)

    member = %{id: ctx.member.id, access_level: Binding.comment_access()}
    assert {:ok, %{"0_membership" => single_membership}} = Groups.add_members(ctx.creator, ctx.single_group_space.id, [member])
    assert {:ok, %{"0_membership" => other_space_membership}} = Groups.add_members(ctx.creator, ctx.other_space.id, [member])

    standard = Access.get_group!(group_id: ctx.group.id, tag: :standard)
    full_access = Access.get_group!(group_id: ctx.group.id, tag: :full_access)
    standard_membership = Access.get_group_membership!(group_id: standard.id, person_id: ctx.member.id)
    other_person_membership = Access.get_group_membership!(group_id: full_access.id, person_id: ctx.creator.id)
    assert {:ok, full_access_membership} = Access.create_group_membership(%{group_id: full_access.id, person_id: ctx.member.id})
    assert {:ok, _} = Access.create_group(%{group_id: ctx.group.id, tag: :anonymous})

    sources = ["access_group_memberships", "access_groups"]

    {{:ok, single_changes}, single_selects} =
      QueryCounter.count_selects(sources, fn -> GroupMemberRemoving.run(ctx.creator, ctx.single_group_space, ctx.member.id) end)

    {{:ok, multi_changes}, multi_selects} =
      QueryCounter.count_selects(sources, fn -> GroupMemberRemoving.run(ctx.creator, ctx.group, ctx.member.id) end)

    assert multi_selects == single_selects
    assert single_selects == %{"access_group_memberships" => 1, "access_groups" => 1}

    assert single_changes["standard_membership_deleted"].id == single_membership.id
    assert multi_changes["standard_membership_deleted"].id == standard_membership.id
    assert multi_changes["full_access_membership_deleted"].id == full_access_membership.id
    refute Map.has_key?(multi_changes, "anonymous_membership_deleted")

    refute Access.get_group_membership(single_membership.id)
    refute Access.get_group_membership(standard_membership.id)
    refute Access.get_group_membership(full_access_membership.id)
    assert Access.get_group_membership(other_person_membership.id)
    assert Access.get_group_membership(other_space_membership.id)
  end

  test "GroupMemberRemoving operation creates activity", ctx do
    {:ok, _} = Operately.Operations.GroupMemberRemoving.run(ctx.creator, ctx.group, ctx.member.id)

    activity = from(a in Activity, where: a.action == "space_member_removed" and a.content["space_id"] == ^ctx.group.id) |> Repo.one!()

    assert activity.content["company_id"] == ctx.company.id
    assert activity.content["space_id"] == ctx.group.id
    assert activity.content["member_id"] == ctx.member.id
  end
end
