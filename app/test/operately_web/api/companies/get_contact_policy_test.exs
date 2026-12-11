defmodule OperatelyWeb.Api.Companies.GetContactPolicyTest do
  use OperatelyWeb.TurboCase

  alias Operately.People.ContactDetails

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_company_member(:member)
    |> Factory.add_company_member(:guest, type: :guest)
  end

  test "returns no missing types when no policy is set", ctx do
    ctx = Factory.log_in_person(ctx, :member)
    assert {200, %{required_types: [], missing_types: []}} = get_policy(ctx)
  end

  test "only company-wide methods satisfy the signed-in member's policy", ctx do
    set_policy(ctx)

    assert {:ok, _} =
             ContactDetails.replace(ctx.member, 0, [
               %{type: :phone, label: "Phone", value: "+1 415 555 0100", visibility: :company},
               %{type: :email, label: "Email", value: "work@example.com", viewer_ids: [ctx.creator.id]}
             ])

    member = Factory.log_in_person(ctx, :member)
    assert {200, %{required_types: ["phone", "email"], missing_types: ["email"]}} = get_policy(member)

    assert {:ok, _} =
             ContactDetails.replace(Operately.Repo.reload!(ctx.member), 1, [
               %{type: :phone, label: "Phone", value: "+1 415 555 0100", visibility: :company},
               %{type: :email, label: "Email", value: "work@example.com", visibility: :company}
             ])

    assert {200, %{missing_types: []}} = get_policy(member)
  end

  test "the policy does not apply to outside collaborators", ctx do
    set_policy(ctx)
    guest = Factory.log_in_person(ctx, :guest)
    assert {200, %{required_types: [], missing_types: []}} = get_policy(guest)
  end

  defp get_policy(ctx), do: query(ctx.conn, [:companies, :get_contact_policy], %{})

  defp set_policy(ctx) do
    owner = Factory.log_in_person(ctx, :creator)
    assert {200, _} = mutation(owner.conn, [:companies, :update_contact_policy], %{required_types: [:phone, :email]})
  end
end
