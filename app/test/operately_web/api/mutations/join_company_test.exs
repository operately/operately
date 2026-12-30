defmodule OperatelyWeb.Api.Mutations.JoinCompanyTest do
  use OperatelyWeb.TurboCase

  import Operately.InviteLinksFixtures

  alias Operately.People
  alias Operately.Repo

  setup ctx do
    previous = Application.get_env(:operately, :allow_login_with_email)
    Application.put_env(:operately, :allow_login_with_email, true)
    on_exit(fn -> Application.put_env(:operately, :allow_login_with_email, previous) end)

    invite_link = personal_invite_link_fixture()
    token = invite_link.token

    Map.merge(ctx, %{token: token, invite_link: invite_link})
  end

  test "a temporary restriction preserves the invitation for web and CLI retries", ctx do
    account = Repo.preload(ctx.invite_link, person: :account).person.account
    {:ok, _} = Operately.AccountRestrictions.record(account, :high_volume, Ecto.UUID.generate(), 301)
    inputs = %{token: ctx.token, password: "Aa12345#&!123", password_confirmation: "Aa12345#&!123"}

    for endpoint <- [:join_company, [:cli_auth, :join_company]] do
      assert {429, _} = mutation(ctx.conn, endpoint, inputs)
    end

    assert Repo.reload!(ctx.invite_link).is_active
  end

  test "a private email invitation creates a confirmed account without public signup", ctx do
    previous = Application.get_env(:operately, :allow_signup_with_email)
    Application.put_env(:operately, :allow_signup_with_email, false)
    on_exit(fn -> Application.put_env(:operately, :allow_signup_with_email, previous) end)
    ctx = Factory.setup(ctx)
    person = Operately.PeopleFixtures.person_fixture(%{company_id: ctx.company.id, email: "first@example.com"})
    {:ok, link} = Operately.InviteLinks.PersonalInvitation.create(ctx.creator, person, :email)
    payload = %{token: link.token, password: "InvitePassword123", password_confirmation: "InvitePassword123"}
    assert {200, %{action: "create_account"}} = query(ctx.conn, [:invitations, :get_invitation], %{token: link.token})
    assert {200, _} = mutation(ctx.conn, :join_company, payload)
    account = People.get_account_by_email(person.email)
    assert account.confirmed_at
    assert Repo.reload!(person).account_id == account.id
    assert {400, _} = mutation(ctx.conn, :join_company, payload)
  end

  test "invitation signup honors browser opt-out before the first login", ctx do
    ctx = Factory.setup(ctx)
    person = Operately.PeopleFixtures.person_fixture(%{company_id: ctx.company.id, email: "opt-out@example.com"})
    {:ok, link} = Operately.InviteLinks.PersonalInvitation.create(ctx.creator, person, :email)

    previous = Application.get_env(:operately, :conversion_analytics)
    Application.put_env(:operately, :conversion_analytics, enabled: true, token: "test")
    on_exit(fn -> Application.put_env(:operately, :conversion_analytics, previous) end)

    conn = Plug.Conn.put_req_header(ctx.conn, "dnt", "1")
    assert {200, _} = mutation(conn, :join_company, %{token: link.token, password: "InvitePassword123", password_confirmation: "InvitePassword123"})
    assert Repo.get!(Operately.Analytics.AccountState, Repo.reload!(person).account_id).opted_out
  end

  describe "join_company functionality" do
    setup :register_and_log_in_account

    test "it fails if passwords don't match", ctx do
      payload = %{
        token: ctx.token,
        password: "Aa12345#&!123",
        password_confirmation: "123123123123123"
      }

      assert {400, res} = mutation(ctx.conn, :join_company, payload)
      assert res == %{error: "Bad request", message: "Passwords don't match"}
    end

    test "if fails if token is invalid", ctx do
      payload = %{
        token: "123123123123123",
        password: "Aa12345#&!123",
        password_confirmation: "Aa12345#&!123"
      }

      assert {400, res} = mutation(ctx.conn, :join_company, payload)
      assert res == %{error: "Bad request", message: "Invalid token"}
    end

    test "change password successfully", ctx do
      payload = %{
        token: ctx.token,
        password: "Aa12345#&!123",
        password_confirmation: "Aa12345#&!123"
      }

      assert {200, res} = mutation(ctx.conn, :join_company, payload)
      assert res.result == "Password successfully changed"
    end

    test "rejects provisioning for an established account", ctx do
      person = People.get_person!(ctx.invite_link.person_id) |> Repo.preload(:account)
      account = person.account |> Ecto.Changeset.change(first_login_at: ~U[2026-01-01 00:00:00Z]) |> Repo.update!()
      session_count = Repo.aggregate(People.AccountToken, :count)
      activity_count = Repo.aggregate(Operately.Activities.Activity, :count)

      assert {400, %{message: "Invalid token"}} =
               mutation(ctx.conn, :join_company, %{
                 token: ctx.token,
                 password: "Aa12345#&!123",
                 password_confirmation: "Aa12345#&!123"
               })

      latest = Repo.reload!(account)
      assert latest.hashed_password == account.hashed_password
      assert latest.first_login_at == account.first_login_at
      assert Repo.aggregate(People.AccountToken, :count) == session_count
      assert Repo.aggregate(Operately.Activities.Activity, :count) == activity_count
    end

    test "returns a client error when password validation fails", ctx do
      assert {400, _} =
               mutation(ctx.conn, :join_company, %{
                 token: ctx.token,
                 password: "short",
                 password_confirmation: "short"
               })

      assert Repo.reload!(ctx.invite_link).is_active
    end
  end
end
