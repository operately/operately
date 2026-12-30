defmodule OperatelyWeb.Api.Companies.CreateMemberTest do
  use OperatelyWeb.TurboCase

  alias Operately.Billing
  alias Operately.People

  @add_company_member_input %{
    :full_name => "John Doe",
    :email => "john@your-company.com",
    :title => "Developer",
  }

  test "an existing account gets a private invitation and a reserved seat without membership", ctx do
    Application.put_env(:operately, :pending_personal_invitations, true)
    on_exit(fn -> Application.delete_env(:operately, :pending_personal_invitations) end)
    ctx = ctx |> Factory.setup() |> Factory.log_in_person(:creator)
    recipient = Operately.PeopleFixtures.account_fixture(%{email: @add_company_member_input.email})
    {:ok, _} = People.mark_account_first_login(recipient)
    seats = Billing.active_member_count(ctx.company)

    assert {200, %{invite_link: %{token: nil}}} = mutation(ctx.conn, [:companies, :create_member], @add_company_member_input)
    person = People.get_person_by_email(ctx.company, recipient.email)
    refute person.account_id
    refute People.get_person(recipient, ctx.company)
    assert Billing.active_member_count(ctx.company) == seats + 1
    {:ok, link} = Operately.InviteLinks.get_personal_invite_link_for_person(person.id)
    assert link.intended_account_id == recipient.id
    assert {200, %{people: people}} = query(ctx.conn, [:people, :list], %{include_invite_link: true, include_account: true})
    assert %{has_open_invitation: true, invite_link: %{token: nil}} = Enum.find(people, &(&1.email == recipient.email))
    assert_received {:email, %{text_body: body}}
    assert body =~ link.token
    refute_received {:email, _}

    assert {400, _} = mutation(ctx.conn, [:companies, :create_member], %{@add_company_member_input | email: String.upcase(recipient.email)})
    assert Billing.active_member_count(ctx.company) == seats + 1
    assert {:ok, %{person: joined}} = Operately.Operations.AcceptPersonalInvitation.run(link, {:signed_in, recipient})
    assert joined.id == person.id
    assert Billing.active_member_count(ctx.company) == seats + 1
  end

  test "localized validation retains its field and machine error category", ctx do
    ctx = ctx |> Factory.setup() |> Factory.log_in_person(:creator)
    {:ok, _} = People.update_person(ctx.creator, %{language: "pt-BR"})
    input = Map.put(@add_company_member_input, :full_name, "")
    assert {400, %{error: "Bad request", details: %{field: "full_name"}, message: "O nome não pode ficar em branco"}} =
             mutation(ctx.conn, [:companies, :create_member], input)

    Operately.People.update_person(ctx.creator, %{language: "en"})
    assert {400, %{error: "Bad request", details: %{field: "full_name"}, message: "Name can't be blank"}} =
             mutation(ctx.conn, [:companies, :create_member], input)
  end

  test "email length errors include the limit in the effective language", ctx do
    ctx = ctx |> Factory.setup() |> Factory.log_in_person(:creator)
    input = Map.put(@add_company_member_input, :email, String.duplicate("a", 150) <> "@example.com")

    for {language, expected} <- [
          {"en", "Email should be at most 160 character(s)"},
          {"pt-BR", "O e-mail deve ter no máximo 160 caracteres"}
        ] do
      {:ok, _} = People.update_person(ctx.creator, %{language: language})
      assert {400, %{error: "Bad request", details: %{field: "email"}, message: ^expected}} =
               mutation(ctx.conn, [:companies, :create_member], input)
    end

    {:ok, _} = Operately.People.update_person(ctx.creator, %{language: "en"})
    assert {400, %{details: %{field: "email"}, message: "Email should be at most 160 character(s)"}} =
             mutation(ctx.conn, [:companies, :create_member], input)
  end

  test "multiple invalid fields return a field validation error", ctx do
    ctx = ctx |> Factory.setup() |> Factory.log_in_person(:creator)
    input = %{@add_company_member_input | full_name: "", email: "invalid-email"}

    assert {400, %{error: "Bad request", details: %{field: field}}} =
             mutation(ctx.conn, [:companies, :create_member], input)

    assert field in ["full_name", "email"]
    refute People.get_person_by_email(ctx.company, input.email)
  end

  test "multiple validation errors on email return an email validation error", ctx do
    ctx = ctx |> Factory.setup() |> Factory.log_in_person(:creator)
    input = %{@add_company_member_input | email: String.duplicate("a", 161)}

    assert {400, %{error: "Bad request", details: %{field: "email"}}} =
             mutation(ctx.conn, [:companies, :create_member], input)

    refute People.get_person_by_email(ctx.company, input.email)
  end

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:companies, :create_member], %{})
    end

    test "member account without full access can't invite other members", ctx do
      ctx = register_and_log_in_account(ctx)

      assert {403, res} = mutation(ctx.conn, [:companies, :create_member], @add_company_member_input)

      assert res == %{:error => "Forbidden", :message => "You don't have permission to perform this action"}
    end
  end

  describe "add_company_member functionality" do
    setup :register_and_log_in_account
    setup :promote_to_owner

    test "creates first-time-access token for new member", ctx do
      assert {200, res} = mutation(ctx.conn, [:companies, :create_member], @add_company_member_input)

      assert res.invite_link.token
      assert res.person_id

      person = People.get_person_by_email(ctx.company, @add_company_member_input[:email])
      assert person.id == res.person_id
    end

    test "if account already exists, skips invitation and add account to company", ctx do
      ctx = Factory.add_account(ctx, :account)
      {:ok, _} = People.mark_account_first_login(ctx.account)
      people = Operately.People.list_people(ctx.company.id)

      refute Enum.any?(people, fn p -> p.account_id == ctx.account.id end)

      assert {200, res} = mutation(ctx.conn, [:companies, :create_member], %{
        full_name: @add_company_member_input.full_name,
        email: ctx.account.email,
        title: @add_company_member_input.title,
      })

      refute res.new_account
      refute res.invite_link
      assert res.person_id

      people = Operately.People.list_people(ctx.company.id)

      assert Enum.any?(people, fn p -> p.account_id == ctx.account.id end)
      new_person = Enum.find(people, fn p -> p.account_id == ctx.account.id end)
      new_person = Operately.Repo.preload(new_person, :account)
      assert new_person.account.first_login_at
      assert new_person.id == res.person_id
    end

    test "email already taken", ctx do
      assert {200, _} = mutation(ctx.conn, [:companies, :create_member], @add_company_member_input)
      assert {400, res} = mutation(ctx.conn, [:companies, :create_member], @add_company_member_input)

      assert res == %{:error => "Bad request", :message => "Email has already been taken", :details => %{field: "email"}}
    end

    test "returns a billing limit error when the company is already full", ctx do
      company = enable_billing(ctx.company)
      fill_company_to_member_limit(company)

      assert {400, res} = mutation(ctx.conn, [:companies, :create_member], @add_company_member_input)

      assert res.message ==
               "This company has reached its member limit: 20 of 20 active members. Adding or restoring people is blocked until this company is back within its plan limits."
      assert res.details.code == "member_count_limit_exceeded"
      assert res.details.limit_key == "member_count"
      assert res.details.plan_key == "free"

      refute People.get_person_by_email(company, @add_company_member_input[:email])
    end

    test "email can't be blank", ctx do
      input = put_in(@add_company_member_input, [:email], "")

      assert {400, res} = mutation(ctx.conn, [:companies, :create_member], input)
      assert res == %{:error => "Bad request", :message => "Email can't be blank", :details => %{field: "email"}}
    end

    test "full_name can't be blank", ctx do
      input = put_in(@add_company_member_input, [:full_name], "")

      assert {400, res} = mutation(ctx.conn, [:companies, :create_member], input)
      assert res == %{:error => "Bad request", :message => "Name can't be blank", :details => %{field: "full_name"}}
    end

    test "email can be used to create one and only one account per company", ctx do
      other_ctx = register_and_log_in_account(ctx) |> promote_to_owner()

      assert {200, res} = mutation(ctx.conn, [:companies, :create_member], @add_company_member_input)
      assert res.new_account
      assert res.invite_link

      mark_member_first_login(ctx)

      assert {200, res} = mutation(other_ctx.conn, [:companies, :create_member], @add_company_member_input)
      refute res.new_account
      refute res.invite_link

      assert {400, res} = mutation(ctx.conn, [:companies, :create_member], @add_company_member_input)
      assert res == %{:error => "Bad request", :message => "Email has already been taken", :details => %{field: "email"}}
      assert {400, res} = mutation(other_ctx.conn, [:companies, :create_member], @add_company_member_input)
      assert res == %{:error => "Bad request", :message => "Email has already been taken", :details => %{field: "email"}}
    end
  end

  defp promote_to_owner(ctx) do
    {:ok, _} = Operately.Companies.add_owner(ctx.company_creator, ctx.person.id)
    ctx
  end

  defp mark_member_first_login(ctx) do
    person = People.get_person_by_email(ctx.company, @add_company_member_input[:email])
    account = Operately.Repo.preload(person, :account).account
    {:ok, _} = People.mark_account_first_login(account)
  end

  defp enable_billing(company) do
    Application.put_env(:operately, :billing_enabled, true)
    on_exit(fn -> Application.delete_env(:operately, :billing_enabled) end)

    company
  end

  defp fill_company_to_member_limit(company) do
    needed_people = max(20 - Billing.active_member_count(company), 0)

    if needed_people > 0 do
      Enum.each(1..needed_people, fn index ->
        Operately.PeopleFixtures.person_fixture_with_account(%{
          company_id: company.id,
          full_name: "Create Member Limit #{index}",
          email: "create-member-limit-#{index}@example.com"
        })
      end)
    end
  end
end
