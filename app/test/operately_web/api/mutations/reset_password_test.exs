defmodule OperatelyWeb.Api.Mutations.ResetPasswordTest do
  use OperatelyWeb.TurboCase

  import Ecto.Query, only: [from: 2]
  import Swoosh.TestAssertions

  setup ctx do
    Factory.setup(ctx)
    |> Factory.add_company_member(:member, email: "hello@local.test", password: "Aa12345#&!123")
    |> then(&create_reset_password_token/1)
    |> then(&create_account_session_token/1)
  end

  test "rejects incomplete resets without changing the password or consuming tokens", ctx do
    inputs = %{
      email: ctx.member.email,
      password: "new-password-123",
      password_confirmation: "new-password-123",
      reset_password_token: ctx.reset_password_token
    }

    for field <- Map.keys(inputs),
        incomplete <- [Map.delete(inputs, field), Map.put(inputs, field, nil), Map.put(inputs, field, "")] do
      assert {400, _} = mutation(ctx.conn, :reset_password, incomplete)
    end

    assert {400, _} = mutation(ctx.conn, :reset_password, %{inputs | email: "  "})
    assert {400, _} = mutation(ctx.conn, :reset_password, %{inputs | reset_password_token: "  "})
    assert {400, _} = mutation(ctx.conn, :reset_password, %{inputs | reset_password_token: "invalid", password: ""})

    assert_no_email_sent()
    account = Operately.People.get_account!(ctx.member.account_id)
    assert Operately.People.Account.valid_password?(account, "Aa12345#&!123")
    assert Operately.People.get_account_by_reset_password_token(ctx.reset_password_token).id == account.id
    assert Operately.People.get_account_by_session_token(ctx.session_token).id == account.id
  end

  test "a valid reset link cannot change a throttled account or consume its tokens", ctx do
    account = Operately.People.get_account!(ctx.member.account_id)
    {:ok, _} = Operately.AccountRestrictions.record(account, :high_volume, Ecto.UUID.generate(), 301)

    assert {429, _} =
             mutation(ctx.conn, :reset_password, %{
               email: account.email,
               password: "new-password-123",
               password_confirmation: "new-password-123",
               reset_password_token: ctx.reset_password_token
             })

    assert Operately.People.get_account_by_reset_password_token(ctx.reset_password_token)
    assert Operately.People.get_account_by_session_token(ctx.session_token)
  end

  test "password reset preserves spaces in the password and revokes reset and session tokens", ctx do
    assert Operately.People.get_account_by_reset_password_token(ctx.reset_password_token).id == ctx.member.account_id
    assert Operately.People.get_account_by_session_token(ctx.session_token).id == ctx.member.account_id

    assert {200, %{}} =
             mutation(ctx.conn, :reset_password, %{
               email: "hello@local.test",
               password: " new-password-123 ",
               password_confirmation: " new-password-123 ",
               reset_password_token: ctx.reset_password_token
             })

    account = Operately.People.get_account!(ctx.member.account_id)
    assert Operately.People.Account.valid_password?(account, " new-password-123 ")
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

    test "overlapping resets cannot overwrite the first recovered password" do
      alias Ecto.Adapters.SQL.Sandbox
      alias Operately.People

      Sandbox.unboxed_run(Repo, fn ->
        account = Operately.PeopleFixtures.account_fixture()
        {token, account_token} = People.AccountToken.build_email_token(account, "reset_password")
        Repo.insert!(account_token)
        session_token = People.generate_account_session_token(account)
        parent = self()

        inputs = %{
          email: account.email,
          password: "first-password-123",
          password_confirmation: "first-password-123",
          reset_password_token: token
        }

        try do
          first =
            Task.async(fn ->
              Sandbox.unboxed_run(Repo, fn ->
                Repo.transaction(fn ->
                  assert {200, %{}} = mutation(Phoenix.ConnTest.build_conn(), :reset_password, inputs)
                  send(parent, {:reset, self()})

                  receive do
                    :commit -> :ok
                  after
                    5_000 -> raise "password reset was not released"
                  end
                end)
              end)
            end)

          assert_receive {:reset, resetting}, 5_000

          second =
            Task.async(fn ->
              Sandbox.unboxed_run(Repo, fn ->
                # The first reset has not committed, so this request still sees the token.
                assert People.get_account_by_reset_password_token(token).id == account.id
                send(parent, :token_visible)
                inputs = %{inputs | password: "second-password-123", password_confirmation: "second-password-123"}
                mutation(Phoenix.ConnTest.build_conn(), :reset_password, inputs)
              end)
            end)

          assert_receive :token_visible, 5_000
          assert Task.yield(second, 100) == nil
          send(resetting, :commit)
          assert {:ok, :ok} = Task.await(first)
          assert {403, _} = Task.await(second)
          recovered = People.get_account!(account.id)
          assert People.Account.valid_password?(recovered, "first-password-123")
          refute People.Account.valid_password?(recovered, "second-password-123")
          refute People.get_account_by_reset_password_token(token)
          refute People.get_account_by_session_token(session_token)
        after
          Repo.delete_all(from t in People.AccountToken, where: t.account_id == ^account.id)
          Repo.delete!(account)
        end
      end)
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

    test "an expired reset link remains forbidden", ctx do
      token = from(t in Operately.People.AccountToken, where: t.account_id == ^ctx.member.account_id and t.context == "reset_password")
      assert {1, nil} = Repo.update_all(token, set: [inserted_at: ~N[2020-01-01 00:00:00]])

      assert {403, _} =
               mutation(ctx.conn, :reset_password, %{
                 email: ctx.member.email,
                 password: "new-password-123",
                 password_confirmation: "new-password-123",
                 reset_password_token: ctx.reset_password_token
               })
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
