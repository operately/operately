defmodule OperatelyWeb.Api.Mutations.ResetPasswordTest do
  use OperatelyWeb.TurboCase

  setup ctx do
    Factory.setup(ctx)
    |> Factory.add_company_member(:member, email: "hello@local.test", password: "Aa12345#&!123")
    |> then(&create_reset_password_token/1)
    |> then(&create_account_session_token/1)
  end

  test "password reset revokes reset and session tokens", ctx do
    assert Operately.People.get_account_by_reset_password_token(ctx.reset_password_token).id == ctx.member.account_id
    assert Operately.People.get_account_by_session_token(ctx.session_token).id == ctx.member.account_id

    assert {200, %{}} =
             mutation(ctx.conn, :reset_password, %{
               email: "hello@local.test",
               password: "new-password-123",
               password_confirmation: "new-password-123",
               reset_password_token: ctx.reset_password_token
             })

    account = Operately.People.get_account!(ctx.member.account_id)
    assert Operately.People.Account.valid_password?(account, "new-password-123")
    assert is_nil(Operately.People.get_account_by_reset_password_token(ctx.reset_password_token))
    assert is_nil(Operately.People.get_account_by_session_token(ctx.session_token))
    assert is_nil(Repo.get_by(Operately.People.AccountToken, account_id: account.id))
  end

  describe "security" do
    test "it rejects a replay without changing the recovered password", ctx do
      assert {200, %{}} =
               mutation(ctx.conn, :reset_password, %{
                 email: "hello@local.test",
                 password: "new-password-123",
                 password_confirmation: "new-password-123",
                 reset_password_token: ctx.reset_password_token
               })

      assert {403, _} =
               mutation(ctx.conn, :reset_password, %{
                 email: "hello@local.test",
                 password: "another-password-123",
                 password_confirmation: "another-password-123",
                 reset_password_token: ctx.reset_password_token
               })

      account = Operately.People.get_account!(ctx.member.account_id)
      assert Operately.People.Account.valid_password?(account, "new-password-123")
      refute Operately.People.Account.valid_password?(account, "another-password-123")
    end

    test "it keeps the password and tokens when the password changeset rejects the password", ctx do
      assert Operately.People.get_account_by_reset_password_token(ctx.reset_password_token).id == ctx.member.account_id
      assert Operately.People.get_account_by_session_token(ctx.session_token).id == ctx.member.account_id

      assert {403, _} =
               mutation(ctx.conn, :reset_password, %{
                 email: "hello@local.test",
                 password: "short",
                 password_confirmation: "short",
                 reset_password_token: ctx.reset_password_token
               })

      account = Operately.People.get_account!(ctx.member.account_id)
      assert Operately.People.Account.valid_password?(account, "Aa12345#&!123")
      assert Operately.People.get_account_by_reset_password_token(ctx.reset_password_token).id == account.id
      assert Operately.People.get_account_by_session_token(ctx.session_token).id == account.id
    end

    test "it fails if the reset password token is invalid", ctx do
      assert {403, _} = mutation(ctx.conn, :reset_password, %{
        email: "hello@local.test",
        password: "new-password-123",
        password_confirmation: "new-password-123",
        reset_password_token: "invalid-token"
      })
    end

    test "it fails if password confirmation is invalid", ctx do
      assert {403, _} = mutation(ctx.conn, :reset_password, %{
        email: "hello@local.test",
        password: "new-password-123",
        password_confirmation: "not-the-same",
        reset_password_token: ctx.reset_password_token
      })
    end

    test "it fails if the email is invalid", ctx do
      assert {403, _} = mutation(ctx.conn, :reset_password, %{
        email: "other@email.test",
        password: "new-password-123",
        password_confirmation: "new-password-123",
        reset_password_token: ctx.reset_password_token
      })
    end
  end

  defp create_reset_password_token(ctx) do
    account = Operately.People.get_account!(ctx.member.account_id)
    {hashed, token} = Operately.People.AccountToken.build_email_token(account, "reset_password")
    {:ok, _} = Operately.Repo.insert(token)

    Map.put(ctx, :reset_password_token, hashed)
  end

  defp create_account_session_token(ctx) do
    account = Operately.People.get_account!(ctx.member.account_id)
    token = Operately.People.generate_account_session_token(account)

    Map.put(ctx, :session_token, token)
  end
end
