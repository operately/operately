defmodule OperatelyWeb.Api.Companies.CreateAdminsTest do
  use OperatelyWeb.TurboCase

  import Operately.Support.Api.CompanyAccessHelpers

  alias Operately.Access.Binding
  alias Operately.Billing
  alias Operately.Companies.Company

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_company_member(:member)
  end

  test "requires authentication", ctx do
    assert {401, _} = mutation(ctx.conn, [:companies, :create_admins], %{})
  end

  test "members with edit access cannot promote themselves", ctx do
    ctx =
      ctx
      |> Factory.set_company_access_level(:member, Binding.edit_access())
      |> Factory.log_in_person(:member)

    before = company_access_snapshot(ctx.company)

    assert {403, _} = mutation(ctx.conn, [:companies, :create_admins], %{people_ids: [ctx.member.id]})
    assert company_access_snapshot(ctx.company) == before
  end

  test "admins cannot promote other members with a write-enabled API token", ctx do
    ctx = ctx |> Factory.add_company_admin(:admin) |> Factory.add_api_token(:token, :admin, read_only: false)
    before = company_access_snapshot(ctx.company)

    assert {403, _} = external_mutation(ctx.conn, ctx.token, "companies/create_admins", %{people_ids: [ctx.member.id]})
    assert company_access_snapshot(ctx.company) == before
  end

  test "owners cannot promote members while the company is read-only", ctx do
    ctx = Factory.log_in_person(ctx, :creator)
    {:ok, account} = Billing.get_or_create_billing_account(ctx.company)
    {:ok, _} = Billing.update_billing_account(account, %{access_state: :read_only, access_state_reason: :past_due, access_state_started_at: DateTime.utc_now(), access_state_ends_at: nil})

    assert {403, _} = mutation(ctx.conn, [:companies, :create_admins], %{people_ids: [ctx.member.id]})
  end

  test "owners can promote multiple members", ctx do
    ctx = ctx |> Factory.add_company_member(:another_member) |> Factory.log_in_person(:creator)
    ids = [ctx.member.id, ctx.another_member.id]

    assert {200, _} = mutation(ctx.conn, [:companies, :create_admins], %{people_ids: ids})
    assert Enum.sort(Enum.map(Company.load_admins(ctx.company).admins, & &1.id)) == Enum.sort(ids)
  end

  test "rejects a mixed-company batch without partial writes", ctx do
    ctx = Factory.log_in_person(ctx, :creator)
    foreign_person = Factory.setup(%{}).creator
    assert {:error, :not_found} = Company.get(foreign_person, id: ctx.company.id)
    before = company_access_snapshot(ctx.company)

    assert {400, _} = mutation(ctx.conn, [:companies, :create_admins], %{people_ids: [ctx.member.id, foreign_person.id]})
    assert company_access_snapshot(ctx.company) == before
  end
end
