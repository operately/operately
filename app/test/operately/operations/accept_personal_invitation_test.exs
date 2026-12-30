defmodule Operately.Operations.AcceptPersonalInvitationTest do
  use Operately.DataCase

  alias Ecto.Adapters.SQL.Sandbox
  alias Operately.Activities.Activity
  alias Operately.InviteLinks.PersonalInvitation
  alias Operately.Operations.AcceptPersonalInvitation
  alias Operately.People
  alias Operately.People.{AccountToken, Person}

  @email "alice@example.com"
  @password "AlicePassword123!"

  setup do
    for {key, value} <- [allow_login_with_google: true, allow_login_with_email: true, allow_signup_with_email: false, allow_signup_with_google: false] do
      previous = Application.get_env(:operately, key)
      Application.put_env(:operately, key, value)
      on_exit(fn -> Application.put_env(:operately, key, previous) end)
    end

    :ok
  end

  test "accepting one invitation leaves the other company pending and requires sign-in there" do
    first = invite(Factory.setup(%{}), :email)
    second = invite(Factory.setup(%{}), :manual)

    assert {:ok, %{account: account, person: person}} = AcceptPersonalInvitation.run(first, {:password, @password})
    assert account.confirmed_at
    assert account.first_login_at
    refute account.password_only
    assert person.id == first.person_id
    assert Repo.reload!(person).account_id == account.id
    refute Repo.reload!(first).is_active
    assert {:error, :not_pending} = AcceptPersonalInvitation.run(first, {:signed_in, account})
    assert Repo.reload!(second).is_active
    refute Repo.get!(Person, second.person_id).account_id
    assert {:error, :sign_in_required} = AcceptPersonalInvitation.run(second, {:password, "DifferentPass123"})
    assert {:ok, %{person: other}} = AcceptPersonalInvitation.run(second, {:signed_in, account})
    assert other.id == second.person_id
    assert other.account_id == account.id
  end

  test "manual registration blocks passwordless access even with another company's emailed invitation" do
    first = invite(Factory.setup(%{}), :manual)
    assert {:ok, %{account: account}} = AcceptPersonalInvitation.run(first, {:password, @password})
    refute account.confirmed_at
    assert account.password_only
    assert People.get_account_by_email_and_password(@email, @password).id == account.id
    assert {:error, :forbidden} = People.find_or_create_google_account(%{email: @email})

    ctx = Factory.setup(%{})
    second = invite(ctx, :email)
    assert {:error, :forbidden} = AcceptPersonalInvitation.run(second, google(@email))
    assert Repo.reload!(second).is_active
    refute Repo.get!(Person, second.person_id).account_id

    {token, record} = AccountToken.build_email_token(account, "reset_password")
    Repo.insert!(record)
    assert {:error, :invalid_token} = People.reset_account_password(account, %{password: "DifferentPass123"}, token)

    {:ok, admin} = People.Account.promote_to_admin(ctx.account)
    assert {:ok, _} = People.Credentials.recover_manual_account(admin, account, "FreshPassword123")
    assert {:error, :wrong_account} = AcceptPersonalInvitation.run(second, {:signed_in, account})
    assert {:ok, %{person: person}} = AcceptPersonalInvitation.run(second, google(@email))
    assert person.id == second.person_id
  end

  test "disabled login methods leave the invitation pending" do
    link = invite(Factory.setup(%{}), :manual)
    Application.put_env(:operately, :allow_login_with_google, false)
    Application.put_env(:operately, :allow_login_with_email, false)
    assert {:error, :forbidden} = AcceptPersonalInvitation.run(link, google(@email))
    assert {:error, :forbidden} = AcceptPersonalInvitation.run(link, {:password, @password})
    assert Repo.reload!(link).is_active
  end

  test "only a matching verified Google identity confirms a manually delivered invitation" do
    link = invite(Factory.setup(%{}), :manual)
    assert {:error, :invalid_identity} = AcceptPersonalInvitation.run(link, google(@email, false))
    assert {:error, :invalid_identity} = AcceptPersonalInvitation.run(link, google("other@example.com"))
    assert {:ok, %{account: account}} = AcceptPersonalInvitation.run(link, google(String.upcase(@email)))
    assert account.confirmed_at
    refute account.password_only
  end

  test "an existing account with no first login retains its password and rejects wrong or stale sessions" do
    ctx = Factory.setup(%{}) |> Factory.add_account(:recipient)
    link = invite(ctx, :email, ctx.recipient.email)
    refute ctx.recipient.first_login_at
    assert {:error, :sign_in_required} = AcceptPersonalInvitation.run(link, {:password, @password})
    assert {:error, :wrong_account} = AcceptPersonalInvitation.run(link, {:signed_in, ctx.account})
    {:ok, _} = People.Credentials.revoke(ctx.recipient)
    assert {:error, :wrong_account} = AcceptPersonalInvitation.run(link, {:signed_in, ctx.recipient})
    assert Repo.reload!(ctx.recipient).hashed_password == ctx.recipient.hashed_password

    Repo.update!(change(ctx.recipient, email: "changed@example.com"))
    assert {:error, :recipient_changed} = AcceptPersonalInvitation.run(link, {:password, @password})
  end

  test "rechecks expiry, token, delivery and person under lock" do
    link = invite(Factory.setup(%{}), :email)
    Repo.update!(change(link, expires_at: DateTime.add(DateTime.utc_now(:second), -60)))
    assert {:error, :invite_link_expired} = AcceptPersonalInvitation.run(link, {:password, @password})
    {:ok, fresh} = PersonalInvitation.resend(link, :manual)
    assert {:error, :not_pending} = AcceptPersonalInvitation.run(link, {:password, @password})
    person = Repo.get!(Person, fresh.person_id)
    Repo.update!(change(person, suspended: true))
    assert {:error, :recipient_changed} = AcceptPersonalInvitation.run(fresh, {:password, @password})
    Repo.update!(change(Repo.reload!(person), suspended: false))
    assert {:ok, %{account: account}} = AcceptPersonalInvitation.run(%{fresh | delivery: :email}, {:password, @password})
    assert account.password_only
  end

  test "a conflicting membership rolls back first login and leaves the invitation pending" do
    ctx = Factory.setup(%{}) |> Factory.add_account(:recipient)
    link = invite(ctx, :email, ctx.recipient.email)
    Operately.PeopleFixtures.person_fixture(%{company_id: ctx.company.id, account_id: ctx.recipient.id})
    assert {:error, %Ecto.Changeset{}} = AcceptPersonalInvitation.run(link, {:signed_in, ctx.recipient})
    refute Repo.reload!(ctx.recipient).first_login_at
    assert Repo.reload!(link).is_active
    refute Repo.get!(Person, link.person_id).account_id
  end

  test "concurrent accepts commit a single membership and join event" do
    Sandbox.unboxed_run(Repo, fn ->
      ctx = Factory.setup(%{}) |> Factory.add_account(:recipient)

      try do
        link = invite(ctx, :manual, ctx.recipient.email)
        accept = fn -> AcceptPersonalInvitation.run(link, {:signed_in, ctx.recipient}) end

        {:ok, task} =
          Repo.transact(fn ->
            assert {:ok, _} = accept.()
            parent = self()

            task =
              Task.async(fn ->
                Sandbox.unboxed_run(Repo, fn ->
                  send(parent, :accepting)
                  accept.()
                end)
              end)

            assert_receive :accepting, 5_000
            refute Task.yield(task, 100)
            {:ok, task}
          end)

        assert {:error, :not_pending} = Task.await(task)
        assert 1 == Repo.aggregate(from(a in Activity, where: a.author_id == ^link.person_id and a.action == "company_member_joined"), :count)
      after
        Repo.delete!(ctx.company)
        Repo.delete!(ctx.recipient)
        Repo.delete!(ctx.account)
      end
    end)
  end

  defp invite(ctx, delivery, email \\ @email) do
    person = Operately.PeopleFixtures.person_fixture(%{company_id: ctx.company.id, email: email})
    {:ok, link} = PersonalInvitation.create(ctx.creator, person, delivery)
    link
  end

  defp google(email, verified \\ true) do
    {:google,
     %Ueberauth.Auth{
       provider: :google,
       strategy: Ueberauth.Strategy.Google,
       info: %Ueberauth.Auth.Info{email: email},
       extra: %Ueberauth.Auth.Extra{raw_info: %{user: %{"email" => email, "email_verified" => verified}}}
     }}
  end
end
