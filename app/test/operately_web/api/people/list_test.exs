defmodule OperatelyWeb.Api.People.ListTest do
  use OperatelyWeb.TurboCase

  import Operately.CompaniesFixtures
  import Operately.InviteLinksFixtures
  import Operately.PeopleFixtures

  alias Operately.{Repo, People}

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = query(ctx.conn, [:people, :list], %{})
    end

    test "it doesn't return people from other companies", ctx do
      ctx = register_and_log_in_account(ctx)
      me = ctx.person

      company2 = company_fixture(name: "Company 2")
      person_from_other_company = person_fixture(%{company_id: company2.id})

      assert {200, %{people: people}} = query(ctx.conn, [:people, :list], %{})
      assert length(people) == 2 # me and the company creator
      assert Enum.any?(people, fn p -> p.id == Paths.person_id(me) end)
      assert Enum.any?(people, fn p -> p.id == Paths.person_id(ctx.company_creator) end)
      refute find_person_in_response(people, person_from_other_company)
    end
  end

  describe "permissions" do
    setup :register_and_log_in_account

    test "company member can query people from the same company", ctx do
      assert {200, res} = query(ctx.conn, [:people, :list], %{})
      assert length(res.people) == 2 # created in the setup

      people = Enum.map(1..3, fn _ ->
        person_fixture(%{company_id: ctx.company.id})
      end)

      assert {200, res} = query(ctx.conn, [:people, :list], %{})
      assert length(res.people) == 5

      Enum.each(people, fn p ->
        assert Enum.find(res.people, &(&1 == Serializer.serialize(p, level: :full)))
      end)
    end

    test "company member can't query people from another company", ctx do
      %{company: company2, conn: conn2} = register_and_log_in_account(ctx)

      Enum.each(1..3, fn _ ->
        person_fixture(%{company_id: company2.id})
      end)

      assert {200, res} = query(conn2, [:people, :list], %{})
      assert length(res.people) == 5 # 2 from setup2 + 3 just created

      assert {200, res} = query(ctx.conn, [:people, :list], %{})
      assert length(res.people) == 2 # only 2 from the setup

      assert Repo.aggregate(People.Person, :count, :id) == 7 # total
    end

    test "suspended people don't have access", ctx do
      assert {200, res} = query(ctx.conn, [:people, :list], %{})
      assert length(res.people) == 2

      People.update_person(ctx.person, %{suspended_at: DateTime.utc_now()})

      assert {404, _} = query(ctx.conn, [:people, :list], %{})
    end
  end

  describe "get_people functionality" do
    setup :register_and_log_in_account

    test "returns all people from the company", ctx do
      person0 = ctx.company_creator
      person1 = ctx.person
      person2 = person_fixture(company_id: ctx.company.id, full_name: "John Doe")
      person3 = person_fixture(company_id: ctx.company.id, full_name: "Jane Doe")
      person4 = person_fixture(company_id: ctx.company.id, full_name: "Michael Johnson")

      all_people = [person0, person1, person2, person3, person4] |> Enum.sort_by(&(&1.full_name))

      assert {200, res} = query(ctx.conn, [:people, :list], %{})
      assert res == %{people: Serializer.serialize(all_people, level: :full)}
    end

    test "include_suspeded", ctx do
      suspended_person = person_fixture(company_id: ctx.company.id, suspended_at: DateTime.utc_now())
      active_person = person_fixture(company_id: ctx.company.id)

      assert {200, %{people: people}} = query(ctx.conn, [:people, :list], %{include_suspended: true})
      assert find_person_in_response(people, suspended_person)
      assert find_person_in_response(people, active_person)
    end

    test "only_suspended", ctx do
      suspended_person = person_fixture(company_id: ctx.company.id, suspended_at: DateTime.utc_now())
      active_person = person_fixture(company_id: ctx.company.id)

      assert {200, %{people: people}} = query(ctx.conn, [:people, :list], %{only_suspended: true})
      assert find_person_in_response(people, suspended_person)
      refute find_person_in_response(people, active_person)
    end

    test "include_manager", ctx do
      person1 = person_fixture(company_id: ctx.company.id, full_name: "John Doe")
      person2 = person_fixture(company_id: ctx.company.id, full_name: "Jane Doe")
      person3 = person_fixture(company_id: ctx.company.id, full_name: "Michael Johnson", manager_id: person1.id)

      assert {200, res} = query(ctx.conn, [:people, :list], %{include_manager: true})
      assert find_person_in_response(res.people, person1).manager == nil
      assert find_person_in_response(res.people, person2).manager == nil
      assert find_person_in_response(res.people, person3).manager == Serializer.serialize(person1, level: :essential)
    end

    test "members with edit access can list people but cannot see invitation links", ctx do
      ctx = Factory.set_company_access_level(ctx, :person, Operately.Access.Binding.edit_access())
      invited = person_fixture_with_account(%{company_id: ctx.company.id, has_open_invitation: true})
      personal_invite_link_fixture(company_id: ctx.company.id, author_id: ctx.person.id, person_id: invited.id)

      assert {200, res} = query(ctx.conn, [:people, :list], %{include_invite_link: true})
      assert is_nil(find_person_in_response(res.people, invited).invite_link)
    end

    test "admins can see invitation links only when requested", ctx do
      ctx = ctx |> Factory.add_company_admin(:admin) |> Factory.log_in_person(:admin)
      invited = person_fixture_with_account(%{company_id: ctx.company.id, has_open_invitation: true})
      link = personal_invite_link_fixture(company_id: ctx.company.id, author_id: ctx.company_creator.id, person_id: invited.id)

      assert {200, res} = query(ctx.conn, [:people, :list], %{})
      assert is_nil(find_person_in_response(res.people, invited).invite_link)

      assert {200, res} = query(ctx.conn, [:people, :list], %{include_invite_link: true})
      assert find_person_in_response(res.people, invited).invite_link == Serializer.serialize(link, level: :essential)
    end

    test "include_account shows pending status without exposing a manual link", ctx do
      invited = person_fixture(company_id: ctx.company.id, email: "pending@example.com")
      {:ok, _} = Operately.InviteLinks.PersonalInvitation.create(ctx.company_creator, invited, :manual)

      assert {200, %{people: people}} = query(ctx.conn, [:people, :list], %{include_account: true})
      assert %{has_open_invitation: true, invite_link: nil} = find_person_in_response(people, invited)
    end

    test "include_account populates has_open_invitation based on first_login_at", ctx do
      invited = person_fixture_with_account(%{company_id: ctx.company.id, full_name: "Invited Member", has_open_invitation: true})
      active = person_fixture_with_account(%{company_id: ctx.company.id, full_name: "Active Member", has_open_invitation: false})

      assert {200, res} = query(ctx.conn, [:people, :list], %{include_account: true})

      assert find_person_in_response(res.people, invited).has_open_invitation == true
      assert find_person_in_response(res.people, active).has_open_invitation == false
    end

    test "omitting include_account leaves has_open_invitation unset", ctx do
      invited = person_fixture_with_account(%{company_id: ctx.company.id, full_name: "Unloaded Member", has_open_invitation: true})

      assert {200, res} = query(ctx.conn, [:people, :list], %{})

      assert is_nil(find_person_in_response(res.people, invited).has_open_invitation)
    end

    test "include_company_access_levels", ctx do
      ctx =
        ctx
        |> Factory.add_company_admin(:admin)
        |> Factory.add_company_owner(:owner)

      assert {200, res} = query(ctx.conn, [:people, :list], %{include_company_access_levels: true})

      member = find_person_in_response(res.people, ctx.person)
      admin = find_person_in_response(res.people, ctx.admin)
      owner = find_person_in_response(res.people, ctx.owner)

      assert member.access_level == Operately.Access.Binding.view_access()
      assert admin.access_level == Operately.Access.Binding.admin_access()
      assert owner.access_level == Operately.Access.Binding.full_access()
    end
  end

  defp find_person_in_response(people, person) do
    Enum.find(people, fn p -> p.id == Paths.person_id(person) end)
  end
end
