defmodule OperatelyWeb.Api.Companies.UpdateContactPolicyTest do
  use OperatelyWeb.TurboCase

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_company_admin(:admin)
    |> Factory.add_company_member(:member)
  end

  test "admins can replace or clear the company's requirements", ctx do
    admin = Factory.log_in_person(ctx, :admin)

    assert {200, %{required_types: ["phone", "slack"], missing_types: ["phone", "slack"]}} =
             update_policy(admin, ["phone", "slack", "phone"])

    member = Factory.log_in_person(ctx, :member)
    assert {200, %{required_types: ["phone", "slack"]}} = query(member.conn, [:companies, :get_contact_policy], %{})

    assert {200, %{required_types: [], missing_types: []}} = update_policy(admin, [])
    assert {200, %{required_types: []}} = query(member.conn, [:companies, :get_contact_policy], %{})
  end

  test "regular members cannot change the policy", ctx do
    member = Factory.log_in_person(ctx, :member)
    assert {403, _} = update_policy(member, ["phone"])
  end

  defp update_policy(ctx, types), do: mutation(ctx.conn, [:companies, :update_contact_policy], %{required_types: types})
end
