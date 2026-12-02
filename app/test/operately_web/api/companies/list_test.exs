defmodule OperatelyWeb.Api.Companies.ListTest do
  use OperatelyWeb.TurboCase

  import Operately.CompaniesFixtures
  import Operately.PeopleFixtures

  alias Operately.Access.Binding

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = query(ctx.conn, [:companies, :list], %{})
    end
  end

  describe "get_companies functionality" do
    setup :register_and_log_in_account

    test "get companies with nothing extra", ctx do
      company1 = company_fixture(name: "Acmecorp")
      company2 = company_fixture(name: "Dunder Mifflin")

      add_as_admin(ctx.person, company1)
      add_as_admin(ctx.person, company2)

      person_fixture(company_id: company1.id)
      person_fixture(company_id: company1.id)
      person_fixture(company_id: company2.id)

      assert {200, res} = query(ctx.conn, [:companies, :list], %{})
      assert length(res.companies) == 3
      assert find_in_response(res, ctx.company) == Serializer.serialize(ctx.company, level: :full)
      assert find_in_response(res, company1) == Serializer.serialize(company1, level: :full)
      assert find_in_response(res, company2) == Serializer.serialize(company2, level: :full)
    end

    test "include_member_count doesn't include suspended members", ctx do
      person_fixture(company_id: ctx.company.id)
      person_fixture(company_id: ctx.company.id, suspended_at: DateTime.utc_now())

      assert {200, res} = query(ctx.conn, [:companies, :list], %{include_member_count: true})
      assert length(res.companies) == 1

      assert hd(res.companies).member_count == 3
    end

    test "is_company_owner filters to only owned companies", ctx do
      # ctx.company is created by register_and_log_in_account with ctx.person as member (not owner)
      # Create another company where the logged-in user is a member but not owner
      other_company = company_fixture(name: "Other Corp")
      add_as_admin(ctx.person, other_company)

      # Add an owner to ctx.company
      owner = person_fixture_with_account(%{company_id: ctx.company.id})
      group = Operately.Access.get_group!(company_id: ctx.company.id, tag: :full_access)
      {:ok, _} = Operately.Access.add_to_group(group, person_id: owner.id)

      # Without filter, both companies are returned
      assert {200, res} = query(ctx.conn, [:companies, :list], %{})
      assert length(res.companies) == 2

      # With is_company_owner: true, only owned companies are returned
      # The logged-in user (ctx.person) is not an owner of any company
      assert {200, res} = query(ctx.conn, [:companies, :list], %{is_company_owner: true})
      assert length(res.companies) == 0
    end

    test "is_company_owner returns owned companies for company creator", ctx do
      # The company creator from register_and_log_in_account is an owner
      assert {200, res} = query(ctx.conn, [:companies, :list], %{is_company_owner: true})
      # ctx.person is not owner, so 0 results
      assert length(res.companies) == 0

      # Make ctx.person an owner of ctx.company
      group = Operately.Access.get_group!(company_id: ctx.company.id, tag: :full_access)
      {:ok, _} = Operately.Access.add_to_group(group, person_id: ctx.person.id)

      assert {200, res} = query(ctx.conn, [:companies, :list], %{is_company_owner: true})
      assert length(res.companies) == 1
      assert hd(res.companies).id == OperatelyWeb.Paths.company_id(ctx.company)
    end

    test "can_manage_billing returns admin-owned and owner-owned companies", ctx do
      admin_company = company_fixture(name: "Admin Corp")
      owner_company = company_fixture(name: "Owner Corp")
      member_company = company_fixture(name: "Member Corp")

      add_as_admin(ctx.person, admin_company)
      add_as_owner(ctx.person, owner_company)
      add_as_member(ctx.person, member_company)

      assert {200, res} = query(ctx.conn, [:companies, :list], %{can_manage_billing: true})

      returned_ids = Enum.map(res.companies, & &1.id)

      assert OperatelyWeb.Paths.company_id(admin_company) in returned_ids
      assert OperatelyWeb.Paths.company_id(owner_company) in returned_ids
      refute OperatelyWeb.Paths.company_id(member_company) in returned_ids
      refute OperatelyWeb.Paths.company_id(ctx.company) in returned_ids
    end
  end

  test "retained sessions select only active companies, including owner and billing lists", ctx do
    ctx = ctx |> Factory.setup() |> Factory.add_company_owner(:member) |> Factory.preload(:member, :account) |> Factory.log_in_person(:member)
    ctx.member.account |> Ecto.Changeset.change(first_login_at: DateTime.utc_now() |> DateTime.truncate(:second)) |> Repo.update!()
    other = Factory.add_company(ctx, :other, ctx.member.account).other
    conn = delete_req_header(ctx.conn, "x-company-id")
    filters = [%{}, %{is_company_owner: true}, %{can_manage_billing: true}]

    for filter <- filters do
      assert {200, %{companies: companies}} = query(conn, [:companies, :list], filter)
      assert Enum.any?(companies, &(&1.id == Paths.company_id(ctx.company)))
    end

    assert {:ok, _} = Operately.Operations.CompanyMemberRemoving.run(ctx.creator, Operately.Repo.reload(ctx.member))

    for filter <- filters do
      assert {200, %{companies: companies}} = query(conn, [:companies, :list], filter)
      assert Enum.map(companies, & &1.id) == [Paths.company_id(other)]
    end

    other_conn = put_req_header(conn, "x-company-id", Paths.company_id(other))
    assert {200, _} = query(other_conn, [:companies, :get], %{})
    assert Operately.People.get_account_by_session_token(get_session(conn, :account_token)).id == ctx.member.account_id

    other_person = Operately.People.get_person(ctx.member.account, other)
    assert {:ok, _} = Operately.Operations.CompanyMemberRemoving.run(other_person, other_person)
    assert {200, %{companies: []}} = query(conn, [:companies, :list], %{})
    assert {200, _} = query(conn, [:people, :get_account], %{})
  end

  test "an account session remains usable in another company after its person is deleted", ctx do
    ctx = ctx |> Factory.setup() |> Factory.add_company_member(:member) |> Factory.preload(:member, :account) |> Factory.log_in_person(:member)
    assert is_nil(ctx.member.account.first_login_at)
    other = Factory.add_company(ctx, :other, ctx.member.account).other
    assert {:ok, _} = Operately.Operations.CompanyMemberRemoving.run(ctx.creator, ctx.member)
    refute Repo.get(Operately.People.Person, ctx.member.id)
    assert {404, _} = query(ctx.conn, [:companies, :get], %{})
    conn = delete_req_header(ctx.conn, "x-company-id")
    assert {200, %{companies: [company]}} = query(conn, [:companies, :list], %{})
    assert company.id == Paths.company_id(other)
    assert {200, _} = query(put_req_header(conn, "x-company-id", Paths.company_id(other)), [:companies, :get], %{})
  end

  test "company selection excludes either inactive membership field", ctx do
    ctx = ctx |> Factory.setup() |> Factory.log_in_person(:creator)
    conn = delete_req_header(ctx.conn, "x-company-id")

    for attrs <- [%{suspended: true, suspended_at: nil}, %{suspended: false, suspended_at: DateTime.utc_now() |> DateTime.truncate(:second)}] do
      ctx.creator |> Repo.reload!() |> Ecto.Changeset.change(attrs) |> Repo.update!()
      assert Map.take(Repo.reload!(ctx.creator), [:suspended, :suspended_at]) == attrs

      for filter <- [%{}, %{is_company_owner: true}, %{can_manage_billing: true}] do
        assert {200, %{companies: []}} = query(conn, [:companies, :list], filter)
      end
    end
  end

  defp find_in_response(res, company) do
    Enum.find(res.companies, fn c -> c.id == OperatelyWeb.Paths.company_id(company) end)
  end

  defp add_as_admin(person, company) do
    member = add_as_member(person, company)
    grant_company_access(member, company, Binding.admin_access())
    member
  end

  defp add_as_owner(person, company) do
    member = add_as_member(person, company)
    grant_company_access(member, company, Binding.full_access())
    member
  end

  defp add_as_member(person, company) do
    account = Operately.People.get_account!(person.account_id)

    person_fixture(%{
      company_id: company.id,
      account_id: account.id,
      full_name: "John Doe",
      email: "john@jobh.com",
      avatar_url: "",
      title: "COO",
    })
  end

  defp grant_company_access(person, company, access_level) do
    context = Operately.Access.get_context!(company_id: company.id)
    {:ok, _} = Operately.Access.bind(context, person_id: person.id, level: access_level)
  end
end
