defmodule OperatelyWeb.Api.Mutations.RequestPasswordResetTest do
  use OperatelyWeb.TurboCase

  import Ecto.Query, only: [from: 2]
  import Swoosh.TestAssertions

  alias Operately.People.AccountToken

  for {label, inputs} <- [{"omitted", %{}}, {"null", %{email: nil}}] do
    test "returns a bad request when the email is #{label}", %{conn: conn} do
      assert {400, %{error: "Bad request", message: message}} = request_password_reset(conn, unquote(Macro.escape(inputs)))
      assert is_binary(message)
      assert reset_tokens() == []
      assert_no_email_sent()
    end
  end

  test "creates a reset token and sends an email for a registered address", ctx do
    %{account: %{id: account_id, email: email}} = Factory.add_account(ctx, :account)

    assert request_password_reset(ctx.conn, %{email: email}) == {200, %{}}
    assert [%AccountToken{account_id: ^account_id, sent_to: ^email}] = reset_tokens()
    assert_email_sent(to: email)
  end

  test "returns the same success for an unregistered address without sending an email", %{conn: conn} do
    assert request_password_reset(conn, %{email: "unregistered@example.com"}) == {200, %{}}
    assert reset_tokens() == []
    assert_no_email_sent()
  end

  defp request_password_reset(conn, inputs) do
    mutation(conn, :request_password_reset, Jason.encode!(inputs))
  end

  defp reset_tokens do
    Repo.all(from token in AccountToken, where: token.context == "reset_password")
  end
end
