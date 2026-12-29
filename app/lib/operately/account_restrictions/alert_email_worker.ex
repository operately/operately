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

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"event_id" => id, "recipient" => recipient}}) do
    if recipient in SystemSettings.security_alert_recipients() and BaseMailer.email_delivery_configured?() do
      event = Repo.get!(Event, id)
      event = if Event.admin_flag?(event), do: %{event | action: :none, expires_at: nil}, else: event

      case SecurityAlertEmail.send(recipient, event) do
        {:ok, _} -> :ok
        {:error, _} -> {:error, :delivery_failed}
      end
    else
      :ok
    end
  end
end
