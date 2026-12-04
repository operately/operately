defmodule OperatelyWeb.Api.Mutations.JoinCompanyTest do
  use OperatelyWeb.TurboCase

  import Operately.InviteLinksFixtures

  alias Operately.People
  alias Operately.People.Account
  alias Operately.Repo

  setup ctx do
    invite_link = personal_invite_link_fixture()
    token = invite_link.token

    Map.merge(ctx, %{token: token, invite_link: invite_link})
  end

  describe "join_company functionality" do
    setup :register_and_log_in_account

    test "a retained invitation cannot replace credentials or issue a session", ctx do
      invites = Operately.InviteLinksFixtures.personal_invites_across_companies_fixture()
      password = "VictimPassword123!"
      payload = %{token: invites.invitation_b.token, password: password, password_confirmation: password}
      assert {200, _} = mutation(ctx.conn, :join_company, payload)
      account = Repo.reload!(invites.account)
      sessions = Repo.aggregate(Operately.People.AccountToken, :count)
      bootstrap_sessions = Repo.aggregate(Operately.People.CliAuthSession, :count)
      activities = Repo.aggregate(Operately.Activities.Activity, :count)
      refute Repo.reload!(invites.invitation_a).is_active
      refute Repo.reload!(invites.invitation_b).is_active

      assert {400, response} =
               mutation(ctx.conn, :join_company, %{
                 token: invites.invitation_a.token,
                 password: "ReplacementPassword123!",
                 password_confirmation: "ReplacementPassword123!"
               })

      refute Map.has_key?(response, :bootstrap_token)
      assert Repo.reload!(account).hashed_password == account.hashed_password
      assert Repo.reload!(account).first_login_at == account.first_login_at
      assert Operately.People.get_account_by_email_and_password(account.email, password)
      refute Operately.People.get_account_by_email_and_password(account.email, "ReplacementPassword123!")
      assert Repo.aggregate(Operately.People.AccountToken, :count) == sessions
      assert Repo.aggregate(Operately.People.CliAuthSession, :count) == bootstrap_sessions
      assert Repo.aggregate(Operately.Activities.Activity, :count) == activities
    end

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
