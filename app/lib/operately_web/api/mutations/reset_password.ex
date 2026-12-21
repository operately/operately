defmodule OperatelyWeb.Api.Mutations.ResetPassword do
  use TurboConnect.Mutation

  alias Operately.People

  inputs do
    field? :email, :string, null: true
    field? :password, :string, null: true
    field? :password_confirmation, :string, null: true
    field? :reset_password_token, :string, null: true
  end

  defguardp non_empty_string?(value) when is_binary(value) and value != ""

  def call(_conn, inputs) do
    with(
      token when non_empty_string?(token) <- inputs[:reset_password_token],
      email when non_empty_string?(email) <- inputs[:email],
      password when non_empty_string?(password) <- inputs[:password],
      confirmation when non_empty_string?(confirmation) <- inputs[:password_confirmation],
      true <- password == confirmation,
      %People.Account{email: ^email} = account <- People.get_account_by_reset_password_token(token),
      {:ok, _} <- People.reset_account_password(account, %{password: password}, token)
    ) do
      {:ok, %{}}
    else
      _ -> {:error, :forbidden}
    end
  end
end
