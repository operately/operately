defmodule OperatelyWeb.Api.Companies.ListContactPolicyStatusesTest do
  use OperatelyWeb.TurboCase

  alias Operately.Companies.ContactPolicy
  alias Operately.People.ContactDetails

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_company_admin(:admin)
    |> Factory.add_company_member(:complete)
    |> Factory.add_company_member(:incomplete)
    |> Factory.add_company_member(:guest, type: :guest)
    |> Factory.add_company_member(:suspended, suspended: true)
    |> Factory.add_company_member(:removed, suspended_at: DateTime.utc_now())
  end

  test "admins see missing types for active members without receiving contact values", ctx do
    assert {:ok, _} = ContactPolicy.update(ctx.company, [:email])
    method = %{type: :email, value: "work@example.com", label: "Email"}
    assert {:ok, _} = ContactDetails.replace(ctx.complete, 0, [Map.put(method, :visibility, :company)])
    assert {:ok, _} = ContactDetails.replace(ctx.incomplete, 0, [Map.put(method, :viewer_ids, [ctx.admin.id])])

    admin = Factory.log_in_person(ctx, :admin)
    assert {200, %{members: members}} = list_statuses(admin)

    assert Map.new(members, &{&1.id, &1.missing_types}) == %{
             Paths.person_id(ctx.creator) => ["email"],
             Paths.person_id(ctx.admin) => ["email"],
             Paths.person_id(ctx.complete) => [],
             Paths.person_id(ctx.incomplete) => ["email"]
           }

    assert Enum.all?(members, &(Enum.sort(Map.keys(&1)) == [:avatar_url, :full_name, :id, :missing_types]))
  end

  test "regular members cannot see the report", ctx do
    assert {403, _} = ctx |> Factory.log_in_person(:incomplete) |> list_statuses()
  end

  test "an inactive policy returns an empty report", ctx do
    assert {200, %{members: []}} = ctx |> Factory.log_in_person(:admin) |> list_statuses()
  end

  defp list_statuses(ctx), do: query(ctx.conn, [:companies, :list_contact_policy_statuses], %{})
end
