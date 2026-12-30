defmodule OperatelyWeb.Api.Mutations.RequestPasswordReset do
  use TurboConnect.Mutation

  alias Operately.People.AccountToken
  require Logger

  inputs do
    field :email, :string, null: false
  end

  def call(_conn, %{email: email}) do
    if String.trim(email) == "" do
      {:error, :bad_request}
    else
      request_reset(email)
    end
  end

  defp request_reset(email) do
    with(
      {:ok, account} <- find_account(email),
      {:ok, token} <- Operately.AccountRestrictions.with_access(account, fn -> create_token(account) end),
      {:ok, _} <- send_email(account, token)
    ) do
      {:ok, %{}}
    else
      {:error, :forbidden} -> {:ok, %{}}
      {:error, {:rate_limited, _}} -> {:ok, %{}}

      {:error, :account_not_found} ->
        Logger.info("Password reset requested for non-existent account with email: #{email}")
        # don't expose that an account with this email doesn't exist
        {:ok, %{}}

      {:error, :failed_to_create_token} ->
        Logger.error("Failed to create token for password reset for account with email: #{email}")
        {:error, :internal_server_error}

      {:error, _} ->
        Logger.error("Failed to send email for password reset for account with email: #{email}")
        {:error, :internal_server_error}
    end
  end

  defp find_account(email) do
    case Operately.People.get_account_by_email(email) do
      nil -> {:error, :account_not_found}
      %{password_only: true} -> {:error, :forbidden}
      account -> {:ok, account}
    end
  end

  defp create_token(account) do
    {hashed, token} = AccountToken.build_email_token(account, "reset_password")

    case Operately.Repo.insert(token) do
      {:ok, _} -> {:ok, hashed}
      {:error, _} -> {:error, :failed_to_create_token}
    end
  end

  defp send_email(account, token) do
    OperatelyEmail.Emails.ResetPasswordEmail.send(account, token)
  end
end
