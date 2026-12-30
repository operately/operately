defmodule OperatelyWeb.Api.Mutations.NewInvitationTokenTest do
  use OperatelyWeb.TurboCase

  import Operately.InviteLinksFixtures
  import Operately.PeopleFixtures

  test "resending a pending invitation rotates the private link and throttles repeat sends", ctx do
    ctx = ctx |> Factory.setup() |> Factory.log_in_person(:creator)
    person = person_fixture(%{company_id: ctx.company.id, email: "recipient@example.com"})
    {:ok, link} = Operately.InviteLinks.PersonalInvitation.create(ctx.creator, person, :manual)
    inputs = %{person_id: Paths.person_id(person)}

    assert {200, %{invite_link: %{token: nil}}} = mutation(ctx.conn, [:invitations, :new_invitation_token], inputs)
    renewed = Repo.reload!(link)
    assert renewed.token != link.token
    assert renewed.delivery == :email
    assert_received {:email, %{text_body: body}}
    assert body =~ renewed.token
    assert {429, _} = mutation(ctx.conn, [:invitations, :new_invitation_token], inputs)
    assert Repo.reload!(link).token == renewed.token
  end

  describe "company boundaries" do
    setup ctx do
      ctx |> Factory.setup() |> Factory.log_in_person(:creator)
    end

    test "rejects foreign and missing people without issuing or refreshing invitations", ctx do
      foreign = Factory.setup(%{})
      person = person_fixture_with_account(%{company_id: foreign.company.id, has_open_invitation: true})
      link = personal_invite_link_fixture(%{company_id: foreign.company.id, author_id: foreign.creator.id, person_id: person.id})
      before = Repo.aggregate(Operately.InviteLinks.InviteLink, :count)

      for person_id <- [person.id, Ecto.UUID.generate()] do
        assert {404, _} = mutation(ctx.conn, [:invitations, :new_invitation_token], %{person_id: person_id})
        assert Repo.reload(link) == link
        assert Repo.aggregate(Operately.InviteLinks.InviteLink, :count) == before
      end
    end

    test "rejects an existing invitation belonging to another company", ctx do
      foreign = Factory.setup(%{})
      person = person_fixture_with_account(%{company_id: ctx.company.id, has_open_invitation: true})
      link = personal_invite_link_fixture(%{company_id: foreign.company.id, author_id: foreign.creator.id, person_id: person.id})
      before = Repo.aggregate(Operately.InviteLinks.InviteLink, :count)

      assert {404, _} = mutation(ctx.conn, [:invitations, :new_invitation_token], %{person_id: Paths.person_id(person)})
      assert Repo.reload(link) == link
      assert Repo.aggregate(Operately.InviteLinks.InviteLink, :count) == before
    end
  end

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:invitations, :new_invitation_token], %{})
    end
  end

  describe "permissions" do
    @table [
      %{company: :view_access, expected: 403},
      %{company: :comment_access, expected: 403},
      %{company: :edit_access, expected: 403},
      %{company: :full_access, expected: 200}
    ]

    setup :register_and_log_in_account

    tabletest @table do
      test "if caller has levels company=#{@test.company}, then expect code=#{@test.expected}", ctx do
        set_caller_access_level(ctx, @test.company)
        member = person_fixture_with_account(%{company_id: ctx.company.id, has_open_invitation: true})
        personal_invite_link_fixture(%{company_id: ctx.company.id, author_id: ctx.person.id, person_id: member.id})

        assert {code, res} = mutation(ctx.conn, [:invitations, :new_invitation_token], %{person_id: Paths.person_id(member)})

        assert code == @test.expected

        case @test.expected do
          200 -> assert res.invite_link.token
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "The requested resource was not found"
        end
      end
    end
  end

  describe "new_invitation_token functionality" do
    setup :register_and_log_in_account

    setup ctx do
      member = person_fixture_with_account(%{company_id: ctx.company.id, has_open_invitation: true})
      set_caller_access_level(ctx, :full_access)

      Map.merge(ctx, %{member: member})
    end

    test "new invitation token is issued", ctx do
      personal_invite_link_fixture(%{company_id: ctx.company.id, author_id: ctx.person.id, person_id: ctx.member.id})

      assert {200, res} = mutation(ctx.conn, [:invitations, :new_invitation_token], %{person_id: Paths.person_id(ctx.member)})
      assert res.invite_link.token
    end

    test "creates InviteLink when member has open invitation, but no InviteLink", ctx do
      assert {200, res} = mutation(ctx.conn, [:invitations, :new_invitation_token], %{person_id: Paths.person_id(ctx.member)})

      assert res.invite_link.token
    end

    test "returns error when member doesn't have open invitation", ctx do
      member = person_fixture_with_account(%{company_id: ctx.company.id, has_open_invitation: false})

      assert {400, res} = mutation(ctx.conn, [:invitations, :new_invitation_token], %{person_id: Paths.person_id(member)})

      assert res == %{
               error: "Bad request",
               message: "Team member doesn't have an open invitation."
             }
    end
  end

  #
  # Helpers
  #

  defp set_caller_access_level(ctx, access_level) do
    if access_level == :full_access do
      Operately.Companies.add_owner(ctx.company_creator, ctx.person.id)
    end
  end
end
