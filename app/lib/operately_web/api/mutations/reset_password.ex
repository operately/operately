defmodule OperatelyWeb.Api.Mutations.ResetPassword do
  use TurboConnect.Mutation

  inputs do
    field :email, :string, null: false
    field :password, :string, null: false
    field :password_confirmation, :string, null: false
    field :reset_password_token, :string, null: false
  end

  def call(_conn, inputs) do
    if String.trim(inputs.email) == "" or String.trim(inputs.reset_password_token) == "" or
         inputs.password == "" or inputs.password_confirmation == "" do
      {:error, :bad_request}
    else
      reset_password(inputs)
    end
  end

  defp reset_password(inputs) do
    with(
      {:ok, account} <- find_account(inputs.reset_password_token),
      :ok <- verify_account_email(account, inputs.email),
      :ok <- verify_password_confirmation(inputs),
      :ok <- change_password(account, inputs.password, inputs.reset_password_token)
    ) do
      {:ok, %{}}
    else
      _ -> {:error, :forbidden}
    end
  end

  defp find_account(token) do
    case Operately.People.get_account_by_reset_password_token(token) do
      nil -> {:error, :account_not_found}
      account -> {:ok, account}
    end
  end

  defp verify_account_email(account, email) do
    case account.email == email do
      true -> :ok
      false -> {:error, :forbidden}
    end
  end

  defp verify_password_confirmation(inputs) do
    case inputs.password == inputs.password_confirmation do
      true -> :ok
      false -> {:error, :forbidden}
    end
  end

  defp change_password(account, password, token) do
    case Operately.People.reset_account_password(account, %{password: password}, token) do
      {:ok, _} -> :ok
      {:error, _} -> {:error, :forbidden}
    end
  end
end
