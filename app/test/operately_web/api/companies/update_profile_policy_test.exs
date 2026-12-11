defmodule OperatelyWeb.Api.Companies.UpdateProfilePolicyTest do
  use OperatelyWeb.TurboCase

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_company_admin(:admin)
    |> Factory.add_company_member(:exempt)
    |> Factory.add_company_member(:member)
    |> Factory.add_company_member(:guest, type: :guest)
  end

  test "admins choose manager exemptions without exempting profile pictures", ctx do
    admin = Factory.log_in_person(ctx, :admin)
    assert {200, %{success: true}} = update_policy(admin, [Paths.person_id(ctx.exempt)])

    exempt = Factory.log_in_person(ctx, :exempt)
    assert {200, %{missing_requirements: ["profile_picture"]}} = my_policy(exempt)

    member = Factory.log_in_person(ctx, :member)
    assert {200, %{missing_requirements: ["manager", "profile_picture"]}} = my_policy(member)

    guest = Factory.log_in_person(ctx, :guest)
    assert {200, %{missing_requirements: []}} = my_policy(guest)

    assert {200, %{success: true}} = mutation(admin.conn, [:companies, :update_profile_policy], %{require_profile_picture: false})
    assert {200, %{missing_requirements: []}} = my_policy(exempt)
    assert {200, %{missing_requirements: ["manager"]}} = my_policy(member)
  end

  test "only admins can change the policy and outside collaborators cannot be selected", ctx do
    member = Factory.log_in_person(ctx, :member)
    assert {403, _} = update_policy(member, [])

    admin = Factory.log_in_person(ctx, :admin)
    assert {400, _} = update_policy(admin, [Paths.person_id(ctx.guest)])
  end

  defp update_policy(ctx, ids) do
    mutation(ctx.conn, [:companies, :update_profile_policy], %{require_manager: true, require_profile_picture: true, top_level_member_ids: ids})
  end

  defp my_policy(ctx), do: query(ctx.conn, [:companies, :get_my_profile_policy], %{})
end
