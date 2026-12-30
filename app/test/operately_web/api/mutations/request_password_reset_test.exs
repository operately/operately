defmodule OperatelyWeb.Api.Mutations.RequestPasswordResetTest do
  use OperatelyWeb.TurboCase
  import Swoosh.TestAssertions

  alias Operately.People.AccountToken

  setup ctx, do: Factory.setup(ctx)

  test "rejects missing or blank email without issuing a token or sending email", ctx do
    for inputs <- [%{}, %{email: nil}, %{email: ""}, %{email: "  \t "}] do
      assert {400, _} = mutation(ctx.conn, :request_password_reset, inputs)
    end

    refute Repo.get_by(AccountToken, context: "reset_password")
    assert_no_email_sent()
  end

  test "manual password accounts receive no reset token", ctx do
    account = Repo.update!(Ecto.Changeset.change(ctx.account, password_only: true))
    assert {200, %{}} = mutation(ctx.conn, :request_password_reset, %{email: account.email})
    refute Repo.get_by(AccountToken, context: "reset_password")
    assert_no_email_sent()
  end

  test "returns the same response for registered and unregistered addresses", ctx do
    assert {200, response} = mutation(ctx.conn, :request_password_reset, %{email: ctx.creator.email})
    assert_email_sent(to: ctx.creator.email)

    assert {200, ^response} = mutation(ctx.conn, :request_password_reset, %{email: "unknown@example.test"})
    assert_no_email_sent()
  end
end
