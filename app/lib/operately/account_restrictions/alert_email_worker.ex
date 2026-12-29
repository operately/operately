defmodule Operately.AccountRestrictions.AlertEmailWorker do
  use Oban.Worker, queue: :mailer

  require Logger

  alias Operately.AccountRestrictions.Event
  alias Operately.{Repo, SystemSettings}
  alias OperatelyEmail.Emails.SecurityAlertEmail
  alias OperatelyEmail.Mailers.BaseMailer

  # Enqueue only after the decision commits. Each address gets its own retry cycle.
  def enqueue(event) do
    recipients = SystemSettings.security_alert_recipients()

    if recipients != [] do
      recipients
      |> Enum.map(&new(%{event_id: event.id, recipient: &1}))
      |> Oban.insert_all()
    end

    :ok
  rescue
    error -> Logger.warning("Could not queue security alert for event #{event.id} (#{inspect(error.__struct__)})")
  catch
    :exit, _ -> Logger.warning("Could not queue security alert for event #{event.id}")
  end

  # The test request and job may run on different instances. Load the saved
  # provider and sender into the local mailer cache before checking delivery.
  def test_recipients do
    case SystemSettings.Cache.refresh() do
      nil -> []
      settings -> settings.security_alert_recipients
    end
  end

  def enqueue_test(recipients) do
    recipients
    |> Enum.map(&new(%{test: true, recipient: &1}, max_attempts: 3))
    |> Oban.insert_all()
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"test" => true, "recipient" => recipient}}) do
    # Explicit tests can run with live alerts off, but still honor removals.
    cond do
      recipient not in test_recipients() -> :ok
      not BaseMailer.email_delivery_configured?() -> {:error, :not_configured}
      true -> deliver(recipient, :test)
    end
  end

  def perform(%Oban.Job{args: %{"event_id" => id, "recipient" => recipient}}) do
    if recipient in SystemSettings.security_alert_recipients() and BaseMailer.email_delivery_configured?() do
      event = Repo.get!(Event, id)
      event = if Event.admin_flag?(event), do: %{event | action: :none, expires_at: nil}, else: event

      deliver(recipient, event)
    else
      :ok
    end
  end

  defp deliver(recipient, event) do
    case SecurityAlertEmail.send(recipient, event) do
      {:ok, _} -> :ok
      {:error, _} -> {:error, :delivery_failed}
    end
  end
end
