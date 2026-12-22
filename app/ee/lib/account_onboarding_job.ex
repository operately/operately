defmodule OperatelyEE.AccountOnboardingJob do
  use Oban.Worker
  require Logger

  alias Operately.People.Account
  alias OperatelyEmail.Emails.WelcomeEmail

  @impl Oban.Worker
  def perform(%{args: %{"account_id" => account_id}}) do
    if Application.get_env(:operately, :send_onboarding_emails) do
      case Account.get(:system, id: account_id) do
        {:ok, account} -> deliver(account)
        {:error, :not_found} -> {:discard, "account_not_found"}
      end
    else
      :ok
    end
  end

  defp deliver(account) do
    case WelcomeEmail.send(account) do
      {:ok, _} ->
        :ok

      {:error, {status, _}} when status in 400..499 and status not in [408, 429] ->
        reason = "Welcome email rejected with HTTP status #{status}"
        Logger.warning(reason)
        {:discard, reason}

      {:error, _} = error ->
        error
    end
  end
end
